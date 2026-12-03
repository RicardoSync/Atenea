import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../core/log.dart';
import 'native_bridge.dart';

/// Simula atajos de teclado en la app que estaba activa (copiar/pegar)
/// y le devuelve el foco cuando Atenea se oculta.
///
/// - Windows: API nativa (SendInput).
/// - Linux: no simula Ctrl+C: lee la selección PRIMARY (en Linux, el texto
///   seleccionado ya está ahí). Pega con un teclado virtual del runner
///   (/dev/uinput); sin permiso, el resultado solo queda en el portapapeles.
///   Funciona igual en Wayland y en X11.
/// - macOS: `osascript` (requiere permiso de Accesibilidad).
class KeyboardService {
  KeyboardService(this._bridge);

  final NativeBridge _bridge;
  int _previousWindow = 0;
  bool _canPaste = true;

  /// En Linux la selección se lee directamente, no con Ctrl+C.
  bool get readsSelectionDirectly => Platform.isLinux;

  /// `false` si no se puede pegar el resultado en la app de origen.
  bool get canPaste => _canPaste;

  Future<void> init() async {
    if (Platform.isLinux) {
      _canPaste = await _bridge.canPaste();
      ateneaLog(
        _canPaste
            ? 'pegado automático disponible (uinput)'
            : 'sin /dev/uinput: el resultado quedará en el portapapeles',
      );
    }
  }

  /// Texto seleccionado en la app activa (solo Linux), o `null`.
  Future<String?> readSelection() => _bridge.readSelection();

  /// Recuerda la ventana activa (p. ej. WhatsApp) antes de mostrar Atenea.
  void rememberForegroundWindow() {
    if (Platform.isWindows) _previousWindow = GetForegroundWindow().address;
  }

  /// Devuelve el foco a la ventana recordada. En Linux lo hace el
  /// compositor al ocultar Atenea; solo hay que darle tiempo.
  Future<void> restoreForegroundWindow() async {
    if (Platform.isWindows && _previousWindow != 0) {
      SetForegroundWindow(HWND(Pointer.fromAddress(_previousWindow)));
    }
    await Future<void>.delayed(
      Duration(milliseconds: Platform.isLinux ? 200 : 120),
    );
  }

  /// El atajo global se dispara al *presionar*; hay que esperar a que el
  /// usuario suelte Ctrl/Shift/Espacio o el Ctrl+C simulado saldría como
  /// Ctrl+Shift+C.
  Future<void> waitForModifiersReleased({
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    if (Platform.isLinux) return; // No se simula Ctrl+C.
    if (!Platform.isWindows) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return;
    }
    const keys = [VK_CONTROL, VK_SHIFT, VK_MENU, VK_SPACE, VK_LWIN, VK_RWIN];
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final anyDown = keys.any((k) => GetAsyncKeyState(k) & 0x8000 != 0);
      if (!anyDown) break;
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }

  Future<void> sendCopy() => _sendShortcut('c');

  Future<void> sendPaste() => _sendShortcut('v');

  Future<void> _sendShortcut(String letter) async {
    if (Platform.isWindows) {
      _sendCtrlWindows(letter == 'c' ? VK_C : VK_V);
    } else if (Platform.isLinux) {
      if (letter == 'v' && !await _bridge.paste()) {
        ateneaLog('no se pudo simular Ctrl+V');
      }
    } else if (Platform.isMacOS) {
      await Process.run('osascript', [
        '-e',
        'tell application "System Events" to keystroke "$letter" using command down',
      ]);
    }
  }

  void _sendCtrlWindows(VIRTUAL_KEY key) {
    const count = 4;
    final inputs = calloc<INPUT>(count);
    try {
      void set(int i, VIRTUAL_KEY vk, {bool up = false}) {
        inputs[i].type = INPUT_KEYBOARD;
        inputs[i].ki.wVk = vk;
        if (up) inputs[i].ki.dwFlags = KEYEVENTF_KEYUP;
      }

      set(0, VK_CONTROL);
      set(1, key);
      set(2, key, up: true);
      set(3, VK_CONTROL, up: true);
      SendInput(count, inputs, sizeOf<INPUT>());
    } finally {
      calloc.free(inputs);
    }
  }
}
