#ifndef RUNNER_ATENEA_SHELL_H_
#define RUNNER_ATENEA_SHELL_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Integracion de Atenea con Ubuntu (GNOME), expuesta a Dart
// por el mismo canal que en Windows, "atenea/native":
//   Dart -> nativo: registerHotkey, show, hide, isVisible, setTrayTooltip,
//                   quit, readSelection, canPaste, paste
//   nativo -> Dart: hotkey, blur, trayOpen, traySettings, trayQuit
//
// La ventana usa X11 (XWayland en sesiones Wayland, ver main.cc); el resto
// funciona igual en Wayland y en X11.
//
// Diferencias con Windows:
//   - Atajo global: Wayland no deja capturar teclas globales; se registra un
//     atajo personalizado de GNOME que ejecuta `atenea --hotkey`, y esa
//     segunda instancia le pasa el aviso a la primera por D-Bus.
//   - Bandeja: AppIndicator (extension de Ubuntu), cargado en tiempo de
//     ejecucion para no exigir el paquete -dev al compilar.
//   - Copiar: se lee la seleccion PRIMARY (el texto seleccionado), sin
//     simular Ctrl+C.
//   - Pegar: teclado virtual con /dev/uinput, si el usuario tiene permiso.
typedef struct _AteneaShell AteneaShell;

AteneaShell* atenea_shell_new(GtkWindow* window, FlView* view);

void atenea_shell_free(AteneaShell* shell);

// Envia un evento sin argumentos a Dart (p. ej. "hotkey" o "trayOpen").
void atenea_shell_notify(AteneaShell* shell, const char* method);

#endif  // RUNNER_ATENEA_SHELL_H_
