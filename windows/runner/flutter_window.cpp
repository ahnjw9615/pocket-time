#include "flutter_window.h"

#include <flutter_windows.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <optional>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  desktop_ = std::make_unique<DesktopPartner>(
      GetHandle(), flutter_controller_->engine()->messenger());

  flutter::MethodChannel<flutter::EncodableValue> channel(
      flutter_controller_->engine()->messenger(), "pocket_time/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel.SetMethodCallHandler([this](const auto& call, auto result) {
    const auto& method = call.method_name();
    HWND hwnd = GetHandle();
    if (method == "close") {
      PostMessage(hwnd, WM_CLOSE, 0, 0);
    } else if (method == "compact") {
      const auto* size = std::get_if<std::vector<int32_t>>(call.arguments());
      if (!size || size->size() != 2) {
        result->Error("size", "Expected window dimensions");
        return;
      }
      SetCompact((*size)[0], (*size)[1]);
    } else if (method == "minimize") {
      ShowWindow(hwnd, SW_MINIMIZE);
    } else if (method == "drag") {
      if (GetAsyncKeyState(VK_LBUTTON) & 0x8000) {
        POINT pt{};
        GetCursorPos(&pt);
        ReleaseCapture();
        PostMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, MAKELPARAM(pt.x, pt.y));
      }
    } else if (method == "beginResize" || method == "resize") {
      // Resizing anchors the top left. Use physical client coordinates at
      // event time, even if the mouse has moved again before this call.
      const auto* point = std::get_if<std::vector<int32_t>>(call.arguments());
      if (!point || point->size() != 2) {
        result->Error("invalid_position", "Expected a pair of coordinates");
        return;
      }
      const POINT pt{(*point)[0], (*point)[1]};
      if (method == "beginResize") {
        GetWindowRect(hwnd, &resize_frame_);
        resize_start_ = pt;
        result->Success();
        return;
      }
      const int dx = pt.x - resize_start_.x;
      const int dy = pt.y - resize_start_.y;
      const int delta = std::abs(dx) > std::abs(dy) ? MulDiv(dx, 670, 430) : dy;
      HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      MONITORINFO info = {};
      info.cbSize = sizeof(info);
      GetMonitorInfo(monitor, &info);
      const int minimum = MulDiv(500, FlutterDesktopGetDpiForMonitor(monitor), 96);
      const int available = info.rcWork.bottom - resize_frame_.top;
      const int target = resize_frame_.bottom - resize_frame_.top + delta;
      const int height = std::max(minimum, std::min(target, available));
      SetWindowPos(hwnd, nullptr, 0, 0, MulDiv(height, 430, 670), height,
                   SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  desktop_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == DesktopPartner::kQuitGame) {
    DestroyWindow(hwnd);
    return 0;
  }
  if (desktop_) {
    auto handled = desktop_->HandleMessage(message, wparam, lparam);
    if (handled) return *handled;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
