#include "atenea_shell.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include "resource.h"

namespace {

constexpr int kHotkeyId = 0xA7E1;
constexpr UINT kTrayMessage = WM_APP + 0x41;
constexpr UINT kTrayId = 1;

enum TrayCommand : UINT { kOpen = 1, kSettings = 2, kQuit = 3 };

std::wstring Utf8ToWide(const std::string& text) {
  if (text.empty()) return std::wstring();
  int size = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                 static_cast<int>(text.size()), nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      wide.data(), size);
  return wide;
}

int ReadInt(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return 0;
  if (auto value = std::get_if<int32_t>(&it->second)) return *value;
  if (auto value = std::get_if<int64_t>(&it->second))
    return static_cast<int>(*value);
  return 0;
}

}  // namespace

AteneaShell::AteneaShell(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "atenea/native",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });

  // Esquinas redondeadas de Windows 11 tambien sin barra de titulo.
  DWORD corner = 2;  // DWMWCP_ROUND
  DwmSetWindowAttribute(window_, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */,
                        &corner, sizeof(corner));

  // Si Explorer se reinicia, la bandeja se vacia: hay que volver a agregarse.
  taskbar_created_message_ = RegisterWindowMessageW(L"TaskbarCreated");
  AddTrayIcon();
}

AteneaShell::~AteneaShell() {
  if (hotkey_registered_) UnregisterHotKey(window_, kHotkeyId);
  RemoveTrayIcon();
}

void AteneaShell::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  if (method == "registerHotkey" && args) {
    bool ok = RegisterGlobalHotkey(ReadInt(*args, "modifiers"),
                                   ReadInt(*args, "virtualKey"));
    result->Success(flutter::EncodableValue(ok));
  } else if (method == "show") {
    ShowLauncher();
    result->Success(flutter::EncodableValue(IsWindowVisible(window_) != 0));
  } else if (method == "hide") {
    HideLauncher();
    result->Success();
  } else if (method == "isVisible") {
    result->Success(flutter::EncodableValue(IsWindowVisible(window_) != 0));
  } else if (method == "setTrayTooltip" && args) {
    auto it = args->find(flutter::EncodableValue("tooltip"));
    std::string tooltip;
    if (it != args->end()) {
      if (auto value = std::get_if<std::string>(&it->second)) tooltip = *value;
    }
    SetTrayTooltip(Utf8ToWide(tooltip));
    result->Success();
  } else if (method == "quit") {
    result->Success();
    RemoveTrayIcon();
    DestroyWindow(window_);  // SetQuitOnClose(true) termina el proceso.
  } else {
    result->NotImplemented();
  }
}

bool AteneaShell::RegisterGlobalHotkey(UINT modifiers, UINT virtual_key) {
  if (hotkey_registered_) UnregisterHotKey(window_, kHotkeyId);
  hotkey_registered_ =
      RegisterHotKey(window_, kHotkeyId, modifiers | MOD_NOREPEAT,
                     virtual_key) != FALSE;
  return hotkey_registered_;
}

void AteneaShell::ShowLauncher() {
  // Centrado en el monitor donde esta el cursor.
  POINT cursor;
  GetCursorPos(&cursor);
  MONITORINFO monitor{sizeof(MONITORINFO)};
  GetMonitorInfoW(MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST), &monitor);
  RECT bounds;
  GetWindowRect(window_, &bounds);
  const int width = bounds.right - bounds.left;
  const int height = bounds.bottom - bounds.top;
  const RECT& area = monitor.rcWork;
  const int x = area.left + (area.right - area.left - width) / 2;
  const int y = area.top + (area.bottom - area.top - height) / 3;

  // Windows solo deja pasar al frente a quien recibio la ultima entrada; el
  // atajo nos la dio, pero por si acaso compartimos la entrada del hilo que
  // esta al frente para que la peticion cuente como suya.
  HWND foreground = GetForegroundWindow();
  DWORD foreground_thread =
      foreground ? GetWindowThreadProcessId(foreground, nullptr) : 0;
  DWORD self = GetCurrentThreadId();
  bool attached = foreground_thread && foreground_thread != self &&
                  AttachThreadInput(self, foreground_thread, TRUE);

  SetWindowPos(window_, HWND_TOPMOST, x, y, 0, 0,
               SWP_NOSIZE | SWP_SHOWWINDOW);
  ShowWindow(window_, SW_SHOW);
  BringWindowToTop(window_);
  SetForegroundWindow(window_);

  if (attached) AttachThreadInput(self, foreground_thread, FALSE);
}

void AteneaShell::HideLauncher() { ShowWindow(window_, SW_HIDE); }

void AteneaShell::AddTrayIcon() {
  tray_ = {};
  tray_.cbSize = sizeof(tray_);
  tray_.hWnd = window_;
  tray_.uID = kTrayId;
  tray_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  tray_.uCallbackMessage = kTrayMessage;
  tray_.hIcon = static_cast<HICON>(LoadImageW(
      GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
  wcscpy_s(tray_.szTip, L"Atenea");
  tray_added_ = Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
  if (tray_added_) {
    tray_.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &tray_);
  }
}

void AteneaShell::SetTrayTooltip(const std::wstring& tooltip) {
  if (!tray_added_) AddTrayIcon();
  wcsncpy_s(tray_.szTip, tooltip.c_str(), _TRUNCATE);
  tray_.uFlags = NIF_TIP | NIF_SHOWTIP;
  Shell_NotifyIconW(NIM_MODIFY, &tray_);
}

void AteneaShell::RemoveTrayIcon() {
  if (!tray_added_) return;
  Shell_NotifyIconW(NIM_DELETE, &tray_);
  if (tray_.hIcon) DestroyIcon(tray_.hIcon);
  tray_.hIcon = nullptr;
  tray_added_ = false;
}

void AteneaShell::ShowTrayMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, kOpen, L"Abrir Atenea");
  AppendMenuW(menu, MF_STRING, kSettings, L"Configuración");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, L"Salir");
  SetMenuDefaultItem(menu, kOpen, FALSE);

  POINT cursor;
  GetCursorPos(&cursor);
  // Requisito de Windows para que el menu se cierre al hacer clic fuera.
  SetForegroundWindow(window_);
  UINT command = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
      cursor.x, cursor.y, 0, window_, nullptr);
  PostMessageW(window_, WM_NULL, 0, 0);
  DestroyMenu(menu);

  switch (command) {
    case kOpen:
      Notify("trayOpen");
      break;
    case kSettings:
      Notify("traySettings");
      break;
    case kQuit:
      Notify("trayQuit");
      break;
  }
}

void AteneaShell::Notify(const std::string& method) {
  channel_->InvokeMethod(method, nullptr);
}

std::optional<LRESULT> AteneaShell::HandleMessage(UINT message, WPARAM wparam,
                                                  LPARAM lparam) {
  if (message == WM_HOTKEY && wparam == kHotkeyId) {
    Notify("hotkey");
    return 0;
  }
  if (message == kTrayMessage) {
    switch (LOWORD(lparam)) {
      case NIN_SELECT:
      case NIN_KEYSELECT:
        Notify("trayOpen");
        break;
      case WM_CONTEXTMENU:
        ShowTrayMenu();
        break;
    }
    return 0;
  }
  if (message == taskbar_created_message_ && taskbar_created_message_ != 0) {
    tray_added_ = false;
    std::wstring tip = tray_.szTip;
    AddTrayIcon();
    SetTrayTooltip(tip);
    return 0;
  }
  if (message == WM_ACTIVATE && LOWORD(wparam) == WA_INACTIVE &&
      IsWindowVisible(window_)) {
    Notify("blur");
    // Sin return: Win32Window tambien debe ver WM_ACTIVATE.
  }
  return std::nullopt;
}
