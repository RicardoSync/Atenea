#ifndef RUNNER_ATENEA_SHELL_H_
#define RUNNER_ATENEA_SHELL_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>
#include <shellapi.h>

#include <memory>
#include <optional>
#include <string>

// Integracion de Atenea con Windows, expuesta a Dart por el canal
// "atenea/native":
//   Dart -> nativo: registerHotkey, show, hide, isVisible, setTrayTooltip, quit
//   nativo -> Dart: hotkey, blur, trayOpen, traySettings, trayQuit
class AteneaShell {
 public:
  AteneaShell(HWND window, flutter::BinaryMessenger* messenger);
  ~AteneaShell();

  // Procesa los mensajes que le tocan; std::nullopt si no es uno de ellos.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool RegisterGlobalHotkey(UINT modifiers, UINT virtual_key);
  void ShowLauncher();
  void HideLauncher();
  void AddTrayIcon();
  void SetTrayTooltip(const std::wstring& tooltip);
  void RemoveTrayIcon();
  void ShowTrayMenu();
  void Notify(const std::string& method);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  NOTIFYICONDATAW tray_{};
  bool tray_added_ = false;
  bool hotkey_registered_ = false;
  UINT taskbar_created_message_ = 0;
};

#endif  // RUNNER_ATENEA_SHELL_H_
