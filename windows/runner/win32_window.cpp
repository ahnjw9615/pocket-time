#include "win32_window.h"

#include <dwmapi.h>
#include <flutter_windows.h>
#include <algorithm>

#include "resource.h"

namespace {

/// Window attribute that enables dark mode window decorations.
///
/// Redefined in case the developer's machine has a Windows SDK older than
/// version 10.0.22000.0.
/// See: https://docs.microsoft.com/windows/win32/api/dwmapi/ne-dwmapi-dwmwindowattribute
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

/// Registry key for app theme preference.
///
/// A value of 0 indicates apps should use dark mode. A non-zero or missing
/// value indicates apps should use light mode.
constexpr const wchar_t kGetPreferredBrightnessRegKey[] =
  L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize";
constexpr const wchar_t kGetPreferredBrightnessRegValue[] = L"AppsUseLightTheme";

// The number of Win32Window objects that currently exist.
static int g_active_window_count = 0;

using EnableNonClientDpiScaling = BOOL __stdcall(HWND hwnd);

// Scale helper to convert logical scaler values to physical using passed in
// scale factor
int Scale(int source, double scale_factor) {
  return static_cast<int>(source * scale_factor);
}

// Dynamically loads the |EnableNonClientDpiScaling| from the User32 module.
// This API is only needed for PerMonitor V1 awareness mode.
void EnableFullDpiSupportIfAvailable(HWND hwnd) {
  HMODULE user32_module = LoadLibraryA("User32.dll");
  if (!user32_module) {
    return;
  }
  auto enable_non_client_dpi_scaling =
      reinterpret_cast<EnableNonClientDpiScaling*>(
          GetProcAddress(user32_module, "EnableNonClientDpiScaling"));
  if (enable_non_client_dpi_scaling != nullptr) {
    enable_non_client_dpi_scaling(hwnd);
  }
  FreeLibrary(user32_module);
}

// Let DWM blend Flutter's premultiplied edge pixels with the desktop.
bool EnableShellAlpha(HWND hwnd) {
  HRGN empty = CreateRectRgn(0, 0, 0, 0);
  if (!empty) return false;
  DWM_BLURBEHIND blur{};
  blur.dwFlags = DWM_BB_ENABLE | DWM_BB_BLURREGION;
  blur.fEnable = TRUE;
  blur.hRgnBlur = empty;
  const HRESULT result = DwmEnableBlurBehindWindow(hwnd, &blur);
  DeleteObject(empty);
  return SUCCEEDED(result);
}

// A region can only include or exclude whole pixels. Keep every pixel
// intersecting ShellOutline, so DWM can blend the partially covered ones.
// The left edge is monotone within each cubic. Mirror it for the right edge.
double ShellInset(double y) {
  if (y >= 22 && y <= 625) return 0;

  struct Cubic {
    double a, b, c, d;
    double At(double t) const {
      const double s = 1 - t;
      return s * s * (s * a + 3 * t * b) + t * t * (3 * s * c + t * d);
    }
  };
  struct Edge {
    Cubic x, y;
  };
  constexpr Edge top{{22, 7, 0, 0}, {0, 0, 7, 22}};
  constexpr Edge corner{{0, 0, 9, 28}, {625, 644, 652, 655}};
  // Left half of the bottom curve, split at its midpoint.
  constexpr Edge base{{28, 80, 147.5, 215}, {655, 665, 670, 670}};
  const Edge& edge = y < 22 ? top : (y < 655 ? corner : base);
  double lo = 0, hi = 1;
  for (int i = 0; i < 24; ++i) {
    const double mid = (lo + hi) / 2;
    if (edge.y.At(mid) < y) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return edge.x.At((lo + hi) / 2);
}

HRGN CreateShellRegion(int width, int height, bool alpha) {
  if (width <= 0 || height <= 0) return nullptr;
  HRGN region = CreateRectRgn(0, 0, 0, 0);
  if (!region) return nullptr;
  HRGN band = CreateRectRgn(0, 0, 0, 0);
  if (!band) {
    DeleteObject(region);
    return nullptr;
  }

  const double scale_y = 670.0 / height;
  // Allow for subpixel rounding of the path by the rasterizer. A fraction
  // of a pixel in Y matters especially along the nearly flat bottom edge.
  constexpr double tolerance = 1.0 / 16;
  int start = 0, inset = 0;
  for (int row = 0; row < height; ++row) {
    // For alpha, sample the wider end of the pixel row. Without a compositor,
    // clip to pixel centers instead so there is no opaque fringe.
    const bool top = row * scale_y < 22;
    const double sample = alpha ? (top ? 1 + tolerance : -tolerance) : 0.5;
    const double x = ShellInset((row + sample) * scale_y) * width / 430.0;
    const int next = static_cast<int>(x + (alpha ? -tolerance : 0.5));
    if (next != inset) {
      if (row > start) {
        SetRectRgn(band, inset, start, width - inset, row);
        CombineRgn(region, region, band, RGN_OR);
      }
      start = row;
      inset = next;
    }
  }
  SetRectRgn(band, inset, start, width - inset, height);
  CombineRgn(region, region, band, RGN_OR);
  DeleteObject(band);
  return region;
}

}  // namespace

// Manages the Win32Window's window class registration.
class WindowClassRegistrar {
 public:
  ~WindowClassRegistrar() = default;

  // Returns the singleton registrar instance.
  static WindowClassRegistrar* GetInstance() {
    if (!instance_) {
      instance_ = new WindowClassRegistrar();
    }
    return instance_;
  }

  // Returns the name of the window class, registering the class if it hasn't
  // previously been registered.
  const wchar_t* GetWindowClass();

  // Unregisters the window class. Should only be called if there are no
  // instances of the window.
  void UnregisterWindowClass();

 private:
  WindowClassRegistrar() = default;

  static WindowClassRegistrar* instance_;

  bool class_registered_ = false;
};

WindowClassRegistrar* WindowClassRegistrar::instance_ = nullptr;

const wchar_t* WindowClassRegistrar::GetWindowClass() {
  if (!class_registered_) {
    WNDCLASS window_class{};
    window_class.hCursor = LoadCursor(nullptr, IDC_ARROW);
    window_class.lpszClassName = kWindowClassName;
    window_class.style = CS_HREDRAW | CS_VREDRAW;
    window_class.cbClsExtra = 0;
    window_class.cbWndExtra = 0;
    window_class.hInstance = GetModuleHandle(nullptr);
    window_class.hIcon =
        LoadIcon(window_class.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
    window_class.hbrBackground = 0;
    window_class.lpszMenuName = nullptr;
    window_class.lpfnWndProc = Win32Window::WndProc;
    RegisterClass(&window_class);
    class_registered_ = true;
  }
  return kWindowClassName;
}

void WindowClassRegistrar::UnregisterWindowClass() {
  UnregisterClass(kWindowClassName, nullptr);
  class_registered_ = false;
}

Win32Window::Win32Window() {
  ++g_active_window_count;
}

Win32Window::~Win32Window() {
  --g_active_window_count;
  Destroy();
}

bool Win32Window::Create(const std::wstring& title,
                         const Point& origin,
                         const Size& size) {
  Destroy();

  const wchar_t* window_class =
      WindowClassRegistrar::GetInstance()->GetWindowClass();

  const POINT target_point = {static_cast<LONG>(origin.x),
                              static_cast<LONG>(origin.y)};
  HMONITOR monitor = MonitorFromPoint(target_point, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale_factor = dpi / 96.0;

  MONITORINFO info = {};
  info.cbSize = sizeof(info);
  if (GetMonitorInfo(monitor, &info)) {
    const LONG available = info.rcWork.bottom - info.rcWork.top;
    if (available > 0 && size.height * scale_factor > available) {
      scale_factor = static_cast<double>(available) / size.height;
    }
  }

  region_size_ = {};
  HWND window = CreateWindow(
      window_class, title.c_str(), WS_POPUP | WS_SYSMENU | WS_MINIMIZEBOX,
      Scale(origin.x, scale_factor), Scale(origin.y, scale_factor),
      Scale(size.width, scale_factor), Scale(size.height, scale_factor),
      nullptr, nullptr, GetModuleHandle(nullptr), this);

  if (!window) {
    return false;
  }

  UpdateTheme(window);
  UpdateShell(true);

  return OnCreate();
}

bool Win32Window::Show() {
  return ShowWindow(window_handle_, SW_SHOWNORMAL);
}

// static
LRESULT CALLBACK Win32Window::WndProc(HWND const window,
                                      UINT const message,
                                      WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto window_struct = reinterpret_cast<CREATESTRUCT*>(lparam);
    SetWindowLongPtr(window, GWLP_USERDATA,
                     reinterpret_cast<LONG_PTR>(window_struct->lpCreateParams));

    auto that = static_cast<Win32Window*>(window_struct->lpCreateParams);
    EnableFullDpiSupportIfAvailable(window);
    that->window_handle_ = window;
  } else if (Win32Window* that = GetThisFromHandle(window)) {
    return that->MessageHandler(window, message, wparam, lparam);
  }

  return DefWindowProc(window, message, wparam, lparam);
}

LRESULT
Win32Window::MessageHandler(HWND hwnd,
                            UINT const message,
                            WPARAM const wparam,
                            LPARAM const lparam) noexcept {
  switch (message) {
    case WM_DESTROY:
      window_handle_ = nullptr;
      Destroy();
      if (quit_on_close_) {
        PostQuitMessage(0);
      }
      return 0;

    case WM_DPICHANGED: {
      auto newRectSize = reinterpret_cast<RECT*>(lparam);
      LONG newWidth = newRectSize->right - newRectSize->left;
      LONG newHeight = newRectSize->bottom - newRectSize->top;

      SetWindowPos(hwnd, nullptr, newRectSize->left, newRectSize->top, newWidth,
                   newHeight, SWP_NOZORDER | SWP_NOACTIVATE);

      return 0;
    }
    case WM_SIZE: {
      RECT rect = GetClientArea();
      if (wparam != SIZE_MINIMIZED) UpdateShell(false);
      if (child_content_ != nullptr) {
        // Size and position the child window.
        MoveWindow(child_content_, rect.left, rect.top, rect.right - rect.left,
                   rect.bottom - rect.top, TRUE);
      }
      return 0;
    }

    case WM_ACTIVATE:
      if (child_content_ != nullptr) {
        SetFocus(child_content_);
      }
      return 0;

    case WM_DWMCOMPOSITIONCHANGED:
      UpdateShell(true);
      return 0;

    case WM_DWMCOLORIZATIONCOLORCHANGED:
      UpdateTheme(hwnd);
      return 0;
  }

  return DefWindowProc(window_handle_, message, wparam, lparam);
}

void Win32Window::SetCompact(int width, int height) {
  const bool compact = width > 0 && height > 0;
  if (compact == compact_) return;
  if (compact) GetWindowRect(window_handle_, &console_frame_);
  const auto monitor = MonitorFromRect(&console_frame_, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfo(monitor, &info)) return;
  const auto& work = info.rcWork;
  const int dpi = FlutterDesktopGetDpiForMonitor(monitor);
  const auto& frame = console_frame_;
  const LONG w = compact ? MulDiv(width, dpi, 96) : frame.right - frame.left;
  const LONG h = compact ? MulDiv(height, dpi, 96) : frame.bottom - frame.top;
  const LONG x = (frame.left + frame.right - w) / 2;
  const LONG y = (frame.top + frame.bottom - h) / 2;
  compact_ = compact;
  region_size_ = {};
  SetWindowPos(window_handle_, nullptr,
               std::clamp(x, work.left, std::max(work.left, work.right - w)),
               std::clamp(y, work.top, std::max(work.top, work.bottom - h)),
               w, h, SWP_NOZORDER | SWP_NOACTIVATE);
}

void Win32Window::UpdateShell(bool reset_composition) {
  const RECT frame = GetClientArea();
  if (reset_composition) {
    shell_alpha_ = EnableShellAlpha(window_handle_);
  } else if (frame.right == region_size_.cx && frame.bottom == region_size_.cy) {
    return;
  }
  // Let Flutter blend the card corners, without the console's tapered base.
  const int diameter = MulDiv(shell_alpha_ ? 28 : 36, frame.right, 328);
  HRGN region = compact_
      ? CreateRoundRectRgn(0, 0, frame.right + 1, frame.bottom + 1, diameter, diameter)
      : CreateShellRegion(frame.right, frame.bottom, shell_alpha_);
  if (!region) return;
  // Cache the size before SetWindowRgn, which can re-enter WM_SIZE.
  region_size_ = {frame.right, frame.bottom};
  if (!SetWindowRgn(window_handle_, region, TRUE)) {
    DeleteObject(region);  // The system takes ownership only on success.
    region_size_ = {};
  }
}

void Win32Window::Destroy() {
  OnDestroy();

  if (window_handle_) {
    DestroyWindow(window_handle_);
    window_handle_ = nullptr;
  }
  if (g_active_window_count == 0) {
    WindowClassRegistrar::GetInstance()->UnregisterWindowClass();
  }
}

Win32Window* Win32Window::GetThisFromHandle(HWND const window) noexcept {
  return reinterpret_cast<Win32Window*>(
      GetWindowLongPtr(window, GWLP_USERDATA));
}

void Win32Window::SetChildContent(HWND content) {
  child_content_ = content;
  SetParent(content, window_handle_);
  RECT frame = GetClientArea();

  MoveWindow(content, frame.left, frame.top, frame.right - frame.left,
             frame.bottom - frame.top, true);

  SetFocus(child_content_);
}

RECT Win32Window::GetClientArea() {
  RECT frame;
  GetClientRect(window_handle_, &frame);
  return frame;
}

HWND Win32Window::GetHandle() {
  return window_handle_;
}

void Win32Window::SetQuitOnClose(bool quit_on_close) {
  quit_on_close_ = quit_on_close;
}

bool Win32Window::OnCreate() {
  // No-op; provided for subclasses.
  return true;
}

void Win32Window::OnDestroy() {
  // No-op; provided for subclasses.
}

void Win32Window::UpdateTheme(HWND const window) {
  DWORD light_mode;
  DWORD light_mode_size = sizeof(light_mode);
  LSTATUS result = RegGetValue(HKEY_CURRENT_USER, kGetPreferredBrightnessRegKey,
                               kGetPreferredBrightnessRegValue,
                               RRF_RT_REG_DWORD, nullptr, &light_mode,
                               &light_mode_size);

  if (result == ERROR_SUCCESS) {
    BOOL enable_dark_mode = light_mode == 0;
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE,
                          &enable_dark_mode, sizeof(enable_dark_mode));
  }
}
