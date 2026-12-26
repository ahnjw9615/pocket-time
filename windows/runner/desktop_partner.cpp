#include "desktop_partner.h"

#include <flutter_windows.h>

#include <algorithm>
#include <cmath>

#include "resource.h"

namespace {
using Value = flutter::EncodableValue;
constexpr UINT kTray = WM_APP + 82;
constexpr UINT_PTR kWalk = 1;
constexpr UINT_PTR kDrag = 2;
constexpr int kWidth = 224;
constexpr int kHeight = 240;

template <typename T>
std::optional<T> Read(const flutter::EncodableMap& map, const char* key) {
  const auto it = map.find(Value(key));
  if (it != map.end()) {
    if (const auto* value = std::get_if<T>(&it->second)) return *value;
  }
  return std::nullopt;
}

std::wstring MenuLabel(const flutter::EncodableMap& labels, const char* key) {
  const auto text = Read<std::string>(labels, key);
  if (!text || text->empty()) return {};
  const int length = static_cast<int>(text->size());
  const int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                    text->data(), length, nullptr, 0);
  if (n <= 0) return {};
  std::wstring value(n, L'\0');
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                      text->data(), length, value.data(), n);
  return value;
}
}  // namespace

DesktopPartner::DesktopPartner(HWND game, flutter::BinaryMessenger* messenger)
    : game_(game),
      channel_(messenger, "pocket_time/desktop",
               &flutter::StandardMethodCodec::GetInstance()) {
  WNDCLASSW wc{};
  wc.lpfnWndProc = PetProc;
  wc.hInstance = GetModuleHandle(nullptr);
  wc.hCursor = LoadCursor(nullptr, IDC_HAND);
  wc.lpszClassName = L"PocketTimePartner";
  RegisterClassW(&wc);
  // A layered window routes fully transparent pixels to the window below.
  // WS_EX_TRANSPARENT would also make the partner itself unclickable.
  pet_ = CreateWindowExW(WS_EX_LAYERED | WS_EX_TOPMOST | WS_EX_TOOLWINDOW |
                             WS_EX_NOACTIVATE,
                         wc.lpszClassName, L"Pocket Time Partner", WS_POPUP,
                         0, 0, 0, 0, nullptr, nullptr, wc.hInstance, this);
  tray_.cbSize = sizeof(tray_);
  tray_.hWnd = game_;
  tray_.uID = 1;
  tray_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_.uCallbackMessage = kTray;
  // Use the small, simplified artwork at the taskbar's system scale.
  tray_.hIcon = static_cast<HICON>(LoadImageW(
      wc.hInstance, MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
  wcscpy_s(tray_.szTip, L"Pocket Time");

  channel_.SetMethodCallHandler([this](const auto& call, auto result) {
    const auto& method = call.method_name();
    if (method == "configure") {
      const auto* options = std::get_if<flutter::EncodableMap>(call.arguments());
      if (!options) {
        result->Error("options", "Expected desktop preferences");
        return;
      }
      Configure(*options);
    } else if (method == "image") {
      const auto* data = std::get_if<std::vector<uint8_t>>(call.arguments());
      if (data && data->size() != kWidth * kHeight * 4) {
        result->Error("image", "Expected a 224 x 240 RGBA frame");
        return;
      }
      rgba_ = data ? *data : std::vector<uint8_t>{};
      if (!rgba_.empty() && IsWindowVisible(pet_)) {
        Draw(true);
      } else {
        Layout();
      }
    } else if (method == "show") {
      OpenGame();
    } else if (method == "quit") {
      PostMessage(game_, kQuitGame, 0, 0);
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });
}

DesktopPartner::~DesktopPartner() {
  channel_.SetMethodCallHandler(nullptr);
  if (tray_ready_) Shell_NotifyIconW(NIM_DELETE, &tray_);
  if (tray_.hIcon) DestroyIcon(tray_.hIcon);
  if (pet_) DestroyWindow(pet_);
}

void DesktopPartner::Notify(const char* method, Value value) {
  channel_.InvokeMethod(method, std::make_unique<Value>(std::move(value)));
}

void DesktopPartner::Configure(const flutter::EncodableMap& options) {
  if (const auto labels = Read<flutter::EncodableMap>(options, "menu")) {
    labels_ = {MenuLabel(*labels, "open"), MenuLabel(*labels, "pin"),
               MenuLabel(*labels, "visibility"), MenuLabel(*labels, "reset"),
               MenuLabel(*labels, "quit")};
  }
  if (!tray_ready_) tray_ready_ = Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
  ready_ = true;
  const auto x = Read<int32_t>(options, "x");
  const auto y = Read<int32_t>(options, "y");
  const bool reset = Read<bool>(options, "reset").value_or(false);
  const bool pin = Read<bool>(options, "pinned").value_or(false);
  if (reset) {
    anchor_.reset();
  } else if (x && y) {
    anchor_ = POINT{*x, *y};
  } else if (pin && !pinned_ && pet_ && IsWindowVisible(pet_)) {
    RECT rect{};
    GetWindowRect(pet_, &rect);
    anchor_ = POINT{rect.left, rect.top};
    Remember();
  }
  visible_ = Read<bool>(options, "visible").value_or(true);
  pinned_ = pin;
  scale_ = std::clamp(Read<int32_t>(options, "scale").value_or(100), 80, 125);
  reduced_ = Read<bool>(options, "reduced").value_or(false);
  walking_ = Read<bool>(options, "walking").value_or(false);
  Layout();
}

void DesktopPartner::OpenGame() {
  ShowWindow(game_, IsIconic(game_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(game_);
  if (ready_) Notify("window", Value(true));
}

std::optional<LRESULT> DesktopPartner::HandleMessage(UINT message, WPARAM wparam,
                                                    LPARAM lparam) {
  if (message == taskbar_created_ && ready_) {
    tray_ready_ = Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
    if (!tray_ready_ && !IsWindowVisible(game_)) OpenGame();
  }
  switch (message) {
    case kOpenGame:
      OpenGame();
      return 0;
    case WM_CLOSE:
      if (!ready_) break;
      // Keep a taskbar button if Explorer has no notification area.
      ShowWindow(game_, tray_ready_ ? SW_HIDE : SW_MINIMIZE);
      if (tray_ready_) Notify("window", Value(false));
      return 0;
    case kTray:
      if (lparam == WM_LBUTTONUP) OpenGame();
      if (lparam == WM_RBUTTONUP) Menu();
      return 0;
    case WM_DISPLAYCHANGE:
    case WM_SETTINGCHANGE:
      if (ready_) Layout();
      break;
  }
  return std::nullopt;
}

void DesktopPartner::Menu() {
  if (menu_open_) return;
  menu_open_ = true;
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, 1, labels_.open.c_str());
  SetMenuDefaultItem(menu, 1, FALSE);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 2, labels_.pin.c_str());
  AppendMenuW(menu, MF_STRING, 3, labels_.visibility.c_str());
  AppendMenuW(menu, MF_STRING, 4, labels_.reset.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 5, labels_.quit.c_str());
  POINT cursor{};
  GetCursorPos(&cursor);
  SetForegroundWindow(game_);
  const int selection = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                      cursor.x, cursor.y, 0, game_, nullptr);
  PostMessage(game_, WM_NULL, 0, 0);
  DestroyMenu(menu);
  menu_open_ = false;
  if (selection == 1) OpenGame();
  if (selection == 2) Notify("action", Value("pin"));
  if (selection == 3) Notify("action", Value("visibility"));
  if (selection == 4) Notify("action", Value("reset"));
  if (selection == 5) Notify("action", Value("quit"));
}

void DesktopPartner::Remember() {
  Notify("position", Value(flutter::EncodableList{
      Value(static_cast<int32_t>(anchor_->x)),
      Value(static_cast<int32_t>(anchor_->y))}));
}

void DesktopPartner::Layout(HMONITOR target) {
  if (!pet_) return;
  KillTimer(pet_, kWalk);
  phase_ = 0;
  if (!visible_ || rgba_.empty()) {
    if (GetCapture() == pet_) ReleaseCapture();
    ShowWindow(pet_, SW_HIDE);
    return;
  }
  const auto monitor = target ? target : MonitorFromPoint(
      anchor_.value_or(POINT{}), MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfo(monitor, &info)) return;
  work_ = info.rcWork;
  dpi_ = MulDiv(FlutterDesktopGetDpiForMonitor(monitor), scale_, 100);
  size_ = {MulDiv(kWidth / 2, dpi_, 96), MulDiv(kHeight / 2, dpi_, 96)};
  const int margin = MulDiv(40, dpi_, 96);
  if (!anchor_) {
    anchor_ = POINT{work_.right - size_.cx - margin,
                    work_.bottom - size_.cy - margin};
  }
  anchor_->x = std::clamp(anchor_->x, work_.left,
                          std::max(work_.left, work_.right - size_.cx));
  anchor_->y = std::clamp(anchor_->y, work_.top,
                          std::max(work_.top, work_.bottom - size_.cy));
  Draw();
  ShowWindow(pet_, SW_SHOWNOACTIVATE);
  if (walking_ && !pinned_ && !reduced_) SetTimer(pet_, kWalk, 66, nullptr);
}

void DesktopPartner::Draw(bool keep_position) {
  // Flutter supplies premultiplied RGBA. UpdateLayeredWindow needs BGRA.
  BITMAPINFO bitmap{};
  auto& header = bitmap.bmiHeader;
  header.biSize = sizeof(header);
  header.biWidth = size_.cx;
  header.biHeight = -size_.cy;
  header.biPlanes = 1;
  header.biBitCount = 32;
  header.biCompression = BI_RGB;
  HDC dc = CreateCompatibleDC(nullptr);
  if (!dc) return;
  void* bits = nullptr;
  HBITMAP dib = CreateDIBSection(dc, &bitmap, DIB_RGB_COLORS, &bits, nullptr, 0);
  if (dib) {
    auto* dst = static_cast<uint8_t*>(bits);
    for (int y = 0; y < size_.cy; ++y) {
      const int row = (2 * y + 1) * kHeight / (2 * size_.cy);
      for (int x = 0; x < size_.cx; ++x) {
        const int col = (2 * x + 1) * kWidth / (2 * size_.cx);
        const auto* src = rgba_.data() + 4 * (row * kWidth + col);
        // Keep the sprite pixel-sharp, but average the small curved label
        // and its glyphs at 1x instead of dropping every other sample.
        if (row >= 184 && size_.cx < kWidth && row > 0 && col > 0) {
          for (const int channel : {2, 1, 0, 3}) {
            const auto* p = src + channel;
            *dst++ = static_cast<uint8_t>(
                (p[0] + p[-4] + p[-4 * kWidth] + p[-4 * kWidth - 4] + 2) / 4);
          }
          continue;
        }
        *dst++ = src[2];
        *dst++ = src[1];
        *dst++ = src[0];
        *dst++ = src[3];
      }
    }
    const auto old = SelectObject(dc, dib);
    POINT origin{};
    BLENDFUNCTION blend{AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(pet_, nullptr, keep_position ? nullptr : &*anchor_, &size_, dc, &origin, 0,
                        &blend, ULW_ALPHA);
    SelectObject(dc, old);
    DeleteObject(dib);
  }
  DeleteDC(dc);
}

void DesktopPartner::Move(int dx, int dy) {
  const int x = std::clamp(anchor_->x + MulDiv(dx, dpi_, 96), work_.left,
                           std::max(work_.left, work_.right - size_.cx));
  const int y = std::max(work_.top, anchor_->y + MulDiv(dy, dpi_, 96));
  SetWindowPos(pet_, nullptr, x, y, 0, 0,
               SWP_NOZORDER | SWP_NOSIZE | SWP_NOACTIVATE);
}

void DesktopPartner::Step() {
  if (!anchor_ || !visible_ || !walking_ || rgba_.empty() || pinned_ || reduced_ ||
      menu_open_ || GetCapture() == pet_) return;
  POINT pt{};
  RECT rect{};
  GetCursorPos(&pt);
  GetWindowRect(pet_, &rect);
  if (PtInRect(&rect, pt)) return;
  phase_ = (phase_ + 1) % 180;
  if (phase_ > 90) return;
  // A short walk, a ballistic hop and a long rest at the anchor.
  const double t = phase_ / 90.0;
  const int dx = static_cast<int>(std::round(26 * std::sin(t * 6.283185307)));
  const int jump = phase_ - 45;
  const int dy = std::max(0, 12 - jump * jump / 2);
  Move(dx, -dy);
}

void DesktopPartner::BeginDrag(POINT cursor) {
  pointer_ = grab_ = cursor;
  ScreenToClient(pet_, &grab_);
  grab_dpi_ = dpi_;
  dragging_ = false;
  SetCapture(pet_);
  // An inactive window may stop receiving moves outside its opaque pixels.
  // Follow the cursor only while pressed, without activating the pet.
  SetTimer(pet_, kDrag, 16, nullptr);
}

void DesktopPartner::TrackDrag(POINT cursor) {
  if (std::abs(cursor.x - pointer_.x) >= GetSystemMetrics(SM_CXDRAG) ||
      std::abs(cursor.y - pointer_.y) >= GetSystemMetrics(SM_CYDRAG)) {
    dragging_ = true;
  }
  if (!dragging_ || pinned_) return;
  const auto monitor = MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST);
  const UINT dpi = MulDiv(FlutterDesktopGetDpiForMonitor(monitor), scale_, 100);
  const POINT origin{cursor.x - MulDiv(grab_.x, dpi, grab_dpi_),
                     cursor.y - MulDiv(grab_.y, dpi, grab_dpi_)};
  if (dpi != dpi_) {
    dpi_ = dpi;
    anchor_ = origin;
    size_ = {MulDiv(kWidth / 2, dpi_, 96), MulDiv(kHeight / 2, dpi_, 96)};
    Draw();
  } else {
    SetWindowPos(pet_, nullptr, origin.x, origin.y, 0, 0,
                 SWP_NOZORDER | SWP_NOSIZE | SWP_NOACTIVATE);
  }
}

void DesktopPartner::EndDrag(POINT cursor) {
  TrackDrag(cursor);
  KillTimer(pet_, kDrag);
  ReleaseCapture();
  if (!dragging_) {
    OpenGame();
  } else if (!pinned_) {
    RECT rect{};
    GetWindowRect(pet_, &rect);
    anchor_ = POINT{rect.left, rect.top};
    Layout(MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST));
    Remember();
  }
}

LRESULT CALLBACK DesktopPartner::PetProc(HWND hwnd, UINT msg, WPARAM wp,
                                         LPARAM lp) {
  if (msg == WM_NCCREATE) {
    const auto* create = reinterpret_cast<CREATESTRUCT*>(lp);
    SetWindowLongPtr(hwnd, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(create->lpCreateParams));
  }
  auto* self = reinterpret_cast<DesktopPartner*>(
      GetWindowLongPtr(hwnd, GWLP_USERDATA));
  if (!self) return DefWindowProc(hwnd, msg, wp, lp);
  POINT pt{};
  switch (msg) {
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
    case WM_TIMER:
      if (wp == kWalk) self->Step();
      if (wp == kDrag && GetCapture() == hwnd) {
        GetCursorPos(&pt);
        if (GetAsyncKeyState(VK_LBUTTON) & 0x8000) {
          self->TrackDrag(pt);
        } else {
          self->EndDrag(pt);
        }
      }
      return 0;
    case WM_CAPTURECHANGED:
      KillTimer(hwnd, kDrag);
      return 0;
    case WM_LBUTTONDOWN:
      GetCursorPos(&pt);
      self->BeginDrag(pt);
      return 0;
    case WM_MOUSEMOVE:
      if (!self->hovering_ && GetCapture() != hwnd) {
        TRACKMOUSEEVENT event{sizeof(TRACKMOUSEEVENT), TME_LEAVE, hwnd, 0};
        if (TrackMouseEvent(&event)) {
          self->hovering_ = true;
          self->Notify("hover", Value(true));
        }
      }
      [[fallthrough]];
    case WM_LBUTTONUP:
      if (GetCapture() != hwnd) break;
      GetCursorPos(&pt);
      if (msg == WM_LBUTTONUP) {
        self->EndDrag(pt);
      } else {
        self->TrackDrag(pt);
      }
      return 0;
    case WM_MOUSELEAVE:
      if (self->hovering_) {
        self->hovering_ = false;
        self->Notify("hover", Value(false));
      }
      return 0;
    case WM_RBUTTONUP:
      self->Menu();
      return 0;
    case WM_CLOSE:
      self->Notify("action", Value("visibility"));
      return 0;
  }
  return DefWindowProc(hwnd, msg, wp, lp);
}
