#include "desktop_partner.h"

#include <flutter_windows.h>

#include <cstdio>
#include <cstdlib>

using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;

static void Check(bool valid, const char* message) {
  if (!valid) {
    std::fprintf(stderr, "FAIL: %s\n", message);
    std::exit(EXIT_FAILURE);
  }
}

// Only replace the engine end of the method channel. All native windows,
// monitor bounds, alpha hit tests and message codecs are the real ones.
class TestMessenger : public flutter::BinaryMessenger {
 public:
  void SetMessageHandler(const std::string& channel,
                         flutter::BinaryMessageHandler handler) override {
    handler_ = std::move(handler);
  }

  void Send(const std::string& channel, const uint8_t* data, size_t size,
            flutter::BinaryReply reply) const override {
    const auto call = codec_.DecodeMethodCall(data, size);
    notifications.push_back(call->method_name());
    if (call->method_name() == "hover") {
      const auto* space = std::get_if<int32_t>(call->arguments());
      space_above = space ? *space : -1;
    } else if (call->method_name() == "position") {
      const auto& point = std::get<flutter::EncodableList>(*call->arguments());
      saved = {std::get<int32_t>(point[0]), std::get<int32_t>(point[1])};
    }
  }

  void Call(const char* method, Value value) {
    const auto bytes = codec_.EncodeMethodCall(
        flutter::MethodCall<Value>(method, std::make_unique<Value>(std::move(value))));
    bool ok = false;
    handler_(bytes->data(), bytes->size(), [&ok](const uint8_t* data, size_t size) {
      ok = size > 0 && data[0] == 0;
    });
    Check(ok, method);
  }

  mutable std::vector<std::string> notifications;
  mutable int space_above = -1;
  mutable POINT saved{};

 private:
  const flutter::StandardMethodCodec& codec_ =
      flutter::StandardMethodCodec::GetInstance();
  flutter::BinaryMessageHandler handler_;
};

class DesktopPartnerTest {
  // A monitor transition changes effective DPI while capture is held. Force
  // that same branch on a single display, then return to the original DPI.
  static void CheckDragScale(DesktopPartner& desktop, TestMessenger& messenger) {
    RECT initial{};
    GetWindowRect(desktop.pet_, &initial);
    const POINT start{initial.left + (initial.right - initial.left) / 3,
                      initial.top + (initial.bottom - initial.top) / 3};
    const POINT target{start.x + 48, start.y + 32};
    const auto initial_dpi = desktop.dpi_;
    const auto before = messenger.notifications.size();
    desktop.BeginDrag(start);
    for (int percent : {125, 80, 100}) {
      desktop.scale_ = percent;
      desktop.TrackDrag(target);
      RECT actual{};
      GetWindowRect(desktop.pet_, &actual);
      const int dpi = MulDiv(initial_dpi, percent, 100);
      Check(actual.right - actual.left == MulDiv(168, dpi, 96) &&
                actual.bottom - actual.top == MulDiv(152, dpi, 96),
            "resize during drag");
      Check(target.x - actual.left == MulDiv(start.x - initial.left, dpi, initial_dpi) &&
                target.y - actual.top == MulDiv(start.y - initial.top, dpi, initial_dpi),
            "preserve off-center grab point across scale changes");
      Check(WindowFromPoint(target) == desktop.pet_, "grab stays opaque");
      Check(messenger.notifications.size() == before, "no per-frame position writes");
    }
    desktop.EndDrag(start);
    RECT final_rect{};
    GetWindowRect(desktop.pet_, &final_rect);
    Check(EqualRect(&initial, &final_rect), "no rounding drift on round trip");
    Check(messenger.notifications.size() == before + 1 &&
              messenger.notifications.back() == "position",
          "persist only final drag position");
  }

  static BOOL CALLBACK CollectMonitor(HMONITOR monitor, HDC, LPRECT, LPARAM data) {
    reinterpret_cast<std::vector<HMONITOR>*>(data)->push_back(monitor);
    return TRUE;
  }

  static void CheckMonitorDrag(DesktopPartner& desktop) {
    std::vector<HMONITOR> monitors;
    EnumDisplayMonitors(nullptr, nullptr, CollectMonitor,
                        reinterpret_cast<LPARAM>(&monitors));
    if (monitors.size() < 2) {
      std::puts("Single display: physical monitor transitions skipped.");
      return;
    }
    const auto original = MonitorFromWindow(desktop.pet_, MONITOR_DEFAULTTONEAREST);
    monitors.push_back(original);
    for (auto monitor : monitors) {
      if (MonitorFromWindow(desktop.pet_, MONITOR_DEFAULTTONEAREST) == monitor) continue;
      MONITORINFO info{};
      info.cbSize = sizeof(info);
      Check(GetMonitorInfo(monitor, &info) != FALSE, "monitor work area");
      RECT rect{};
      GetWindowRect(desktop.pet_, &rect);
      const auto& work = info.rcWork;
      desktop.BeginDrag({(rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2});
      desktop.EndDrag({(work.left + work.right) / 2, (work.top + work.bottom) / 2});
      GetWindowRect(desktop.pet_, &rect);
      Check(MonitorFromRect(&rect, MONITOR_DEFAULTTONULL) == monitor &&
                desktop.dpi_ == FlutterDesktopGetDpiForMonitor(monitor),
            "drop on destination monitor at its DPI");
      Check(rect.left >= work.left && rect.top >= work.top &&
                rect.right <= work.right && rect.bottom <= work.bottom,
            "remain inside the destination work area");
    }
  }

 public:
  static void Run(HWND game) {
    TestMessenger messenger;
    DesktopPartner desktop(game, &messenger);
    ICONINFO icon{};
    Check(GetIconInfo(desktop.tray_.hIcon, &icon) != FALSE, "tray icon loads");
    BITMAP bitmap{};
    Check(GetObjectW(icon.hbmColor, sizeof(bitmap), &bitmap) != 0 &&
              bitmap.bmWidth == GetSystemMetrics(SM_CXSMICON) &&
              bitmap.bmHeight == GetSystemMetrics(SM_CYSMICON),
          "tray icon matches system small-icon size");
    DeleteObject(icon.hbmColor);
    DeleteObject(icon.hbmMask);
    HWND pet = desktop.pet_;
    Check(pet && !IsWindowVisible(pet), "empty party");
    Map options{{Value("x"), Value(260)}, {Value("y"), Value(240)}};
    options[Value("menu")] = Value(Map{
        {Value("open"), Value("게임 열기")},
        {Value("quit"), Value("アプリを終了")},
    });
    messenger.Call("configure", Value(options));
    Check(desktop.labels_.open == L"게임 열기" &&
              desktop.labels_.quit == L"アプリを終了",
          "decode localized menu titles as UTF-8");
    options[Value("menu")] = Value(Map{{Value("open"), Value("Open game")}});
    messenger.Call("configure", Value(options));
    Check(desktop.labels_.open == L"Open game", "refresh menu after language change");
    Check(desktop.tray_ready_, "tray registration");
    // Exercise both extrema (40 x 30 source pixels) on a 2x surface.
    std::vector<uint8_t> rgba(336 * 304 * 4);
    for (int y = 6; y < 246; ++y) {
      for (int x = 8; x < 328; ++x) {
        const int offset = (y * 336 + x) * 4;
        rgba[offset + 1] = 160;
        rgba[offset + 3] = 255;
      }
    }
    messenger.Call("image", Value(rgba));
    Check(IsWindowVisible(pet) && GetForegroundWindow() != pet, "no activation");
    RECT rect{};
    GetWindowRect(pet, &rect);
    Check(rect.left + MulDiv(28, desktop.dpi_, 96) == 260 &&
              rect.top + MulDiv(32, desktop.dpi_, 96) == 240,
          "keep saved center and baseline after enlarging the window");
    Check(WindowFromPoint({rect.left + MulDiv(6, desktop.dpi_, 96),
                           rect.top + MulDiv(5, desktop.dpi_, 96)}) == pet &&
              WindowFromPoint({rect.right - MulDiv(6, desktop.dpi_, 96),
                               rect.top + MulDiv(121, desktop.dpi_, 96)}) == pet,
          "outermost sprite pixels remain clickable");
    const POINT center{(rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2};
    Check(WindowFromPoint(center) == pet, "opaque center");
    Check(WindowFromPoint({rect.left + 1, rect.top + 1}) != pet, "alpha click-through");

    const POINT end{center.x + 60, center.y + 40};
    desktop.BeginDrag(center);
    desktop.EndDrag(end);
    RECT moved{};
    GetWindowRect(pet, &moved);
    Check(moved.left == rect.left + 60 && moved.top == rect.top + 40, "drag");
    Check(messenger.notifications == std::vector<std::string>{"position"},
          "drag saves exactly once without opening");
    Check(messenger.saved.x == 320 && messenger.saved.y == 280,
          "save the new position without adding transparent margins");
    CheckDragScale(desktop, messenger);
    options.clear();
    options[Value("pinned")] = Value(true);
    messenger.Call("configure", Value(options));
    desktop.BeginDrag(end);
    desktop.EndDrag(center);
    desktop.Step();
    GetWindowRect(pet, &rect);
    Check(EqualRect(&rect, &moved), "pinned position");

    options[Value("scale")] = Value(125);
    messenger.Call("configure", Value(options));
    GetWindowRect(pet, &rect);
    Check(rect.right - rect.left > moved.right - moved.left, "resize");
    options[Value("scale")] = Value(100);
    options[Value("visible")] = Value(false);
    messenger.Call("configure", Value(options));
    Check(!IsWindowVisible(pet), "hide");
    options[Value("visible")] = Value(true);
    messenger.Call("configure", Value(options));
    for (int i = 0; i < 3; i++) {
      desktop.HandleMessage(WM_CLOSE, 0, 0);
      Check(!IsWindowVisible(game) && IsWindowVisible(pet), "close to tray");
      desktop.BeginDrag(end);
      desktop.EndDrag(end);
      Check(IsWindowVisible(game) && desktop.pet_ == pet, "click reopens same game");
    }
    Check(messenger.notifications.back() == "window", "visibility notification");
    options.clear();
    messenger.Call("configure", Value(options));
    desktop.Step();
    Check(desktop.phase_ == 0, "rest while not exploring");
    options[Value("walking")] = Value(true);
    messenger.Call("configure", Value(options));
    Check(desktop.walking_, "walk during exploration");
    SendMessage(pet, WM_MOUSEMOVE, 0, 0);
    Check(desktop.hovering_ && messenger.notifications.back() == "hover",
          "notify on hover");
    GetWindowRect(pet, &rect);
    const Value progress(Map{
        {Value("below"), Value(false)},
        {Value("rgba"), Value(std::vector<uint8_t>(336 * 144 * 4, 255))},
    });
    Check(messenger.space_above >= 72, "space above reported in logical pixels");
    messenger.Call("bubble", progress);
    RECT bubble{};
    GetWindowRect(desktop.bubble_, &bubble);
    Check(IsWindowVisible(desktop.bubble_) && bubble.bottom == rect.top &&
              bubble.left == rect.left && bubble.right == rect.right,
          "progress above the partner");
    Check(WindowFromPoint({(bubble.left + bubble.right) / 2,
                           (bubble.top + bubble.bottom) / 2}) != desktop.bubble_,
          "progress is click-through");
    auto inset_progress = std::get<Map>(progress);
    inset_progress[Value("headInset")] = Value(38);
    messenger.Call("bubble", Value(inset_progress));
    GetWindowRect(desktop.bubble_, &bubble);
    Check(bubble.bottom == rect.top + MulDiv(38, desktop.dpi_, 96),
          "progress follows the head of the smaller sprite");
    GetWindowRect(pet, &moved);
    Check(EqualRect(&rect, &moved), "countdown refresh does not move partner");
    SendMessage(pet, WM_MOUSELEAVE, 0, 0);
    Check(!desktop.hovering_ && messenger.space_above == -1 &&
              !IsWindowVisible(desktop.bubble_), "hide on leave");
    SendMessage(pet, WM_MOUSEMOVE, 0, 0);
    messenger.Call("bubble", progress);
    desktop.BeginDrag(end);
    Check(!IsWindowVisible(desktop.bubble_), "hide on pickup");
    SendMessage(pet, WM_MOUSEMOVE, 0, 0);
    messenger.Call("bubble", progress);
    Check(!desktop.hovering_ && !IsWindowVisible(desktop.bubble_),
          "ignore stale frame during drag");
    desktop.EndDrag(center);
    CheckMonitorDrag(desktop);
    options[Value("x")] = Value(-1000000);
    options[Value("y")] = Value(-1000000);
    messenger.Call("configure", Value(options));
    GetWindowRect(pet, &rect);
    Check(MonitorFromRect(&rect, MONITOR_DEFAULTTONULL) != nullptr, "monitor fallback");
    SendMessage(pet, WM_MOUSEMOVE, 0, 0);
    Check(messenger.space_above == 0, "partner at top of work area");
    messenger.Call("bubble", Value(Map{
        {Value("below"), Value(true)},
        {Value("headInset"), Value(38)},
        {Value("rgba"), Value(std::vector<uint8_t>(336 * 76 * 4, 255))},
    }));
    GetWindowRect(desktop.bubble_, &bubble);
    Check(IsWindowVisible(desktop.bubble_) && bubble.top == rect.bottom,
          "progress below the partner at the top edge");
    messenger.Call("image", Value());
    Check(!IsWindowVisible(pet) && !IsWindowVisible(desktop.bubble_), "clear on reset");
  }
};

int main() {
  HWND game = CreateWindowExW(WS_EX_NOACTIVATE, L"STATIC", L"Partner Test", WS_POPUP,
                              0, 0, 1, 1, nullptr, nullptr, GetModuleHandle(nullptr), nullptr);
  Check(game != nullptr, "test host");
  DesktopPartnerTest::Run(game);
  DestroyWindow(game);
  std::puts("Windows desktop partner tests passed.");
  return 0;
}
