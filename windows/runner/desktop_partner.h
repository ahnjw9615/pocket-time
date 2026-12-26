#ifndef RUNNER_DESKTOP_PARTNER_H_
#define RUNNER_DESKTOP_PARTNER_H_

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <shellapi.h>

#include <optional>
#include <string>
#include <vector>

class DesktopPartner {
 public:
  DesktopPartner(HWND game, flutter::BinaryMessenger* messenger);
  ~DesktopPartner();
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);
  static constexpr UINT kOpenGame = WM_APP + 80;
  static constexpr UINT kQuitGame = WM_APP + 81;

 private:
  friend class DesktopPartnerTest;
  static LRESULT CALLBACK PetProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp);
  void BeginDrag(POINT cursor);
  void TrackDrag(POINT cursor);
  void EndDrag(POINT cursor);
  void OpenGame();
  void Menu();
  void Remember();
  void Layout(HMONITOR target = nullptr);
  void Draw(bool keep_position = false);
  void UpdateBubble(const flutter::EncodableMap* frame);
  void EndHover();
  void Step();
  void Move(int dx, int dy);
  void Configure(const flutter::EncodableMap& options);
  void Notify(const char* method, flutter::EncodableValue value);

  HWND game_;
  HWND pet_ = nullptr;
  HWND bubble_ = nullptr;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  NOTIFYICONDATAW tray_{};
  const UINT taskbar_created_ = RegisterWindowMessageW(L"TaskbarCreated");
  bool tray_ready_ = false;
  bool ready_ = false;
  bool visible_ = true;
  bool pinned_ = false;
  bool reduced_ = false;
  bool walking_ = false;
  bool hovering_ = false;
  bool dragging_ = false;
  bool menu_open_ = false;
  struct MenuLabels {
    std::wstring open, pin, visibility, reset, quit, update;
  } labels_;
  std::optional<POINT> anchor_;
  POINT pointer_{};
  POINT grab_{};
  UINT grab_dpi_ = 96;
  RECT work_{};
  SIZE size_{};
  UINT dpi_ = 96;
  int scale_ = 100;
  int phase_ = 0;
  std::vector<uint8_t> rgba_;
};

#endif  // RUNNER_DESKTOP_PARTNER_H_
