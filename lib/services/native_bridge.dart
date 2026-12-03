import 'package:flutter/services.dart';

import '../core/log.dart';

/// Canal con el runner nativo, que maneja el atajo global, el icono de la
/// bandeja y la ventana:
///   - Windows: `windows/runner/atenea_shell.cpp`
///   - Linux:   `linux/runner/atenea_shell.cc` (además lee la selección y pega)
class NativeBridge {
  NativeBridge() {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  static const _channel = MethodChannel('atenea/native');

  final _handlers = <String, Future<void> Function()>{};

  /// Eventos del nativo: `hotkey`, `blur`, `trayOpen`, `traySettings`,
  /// `trayQuit`.
  void on(String event, Future<void> Function() handler) {
    _handlers[event] = handler;
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    final handler = _handlers[call.method];
    if (handler == null) {
      ateneaLog('evento nativo sin manejar: ${call.method}');
      return null;
    }
    // No se espera al handler: el nativo no necesita respuesta y así
    // nunca queda bloqueado por un flujo largo (copiar, IA, pegar).
    handler().catchError(
      (Object e) => ateneaLog('error en ${call.method}: $e'),
    );
    return null;
  }

  /// Windows usa [modifiers] y [virtualKey]; Linux, [accelerator] (GNOME).
  Future<bool> registerHotkey({
    required int modifiers,
    required int virtualKey,
    required String accelerator,
  }) async {
    final ok = await _channel.invokeMethod<bool>('registerHotkey', {
      'modifiers': modifiers,
      'virtualKey': virtualKey,
      'accelerator': accelerator,
    });
    return ok ?? false;
  }

  Future<bool> show() async =>
      await _channel.invokeMethod<bool>('show') ?? false;

  Future<void> hide() => _channel.invokeMethod<void>('hide');

  Future<bool> isVisible() async =>
      await _channel.invokeMethod<bool>('isVisible') ?? false;

  Future<void> setTrayTooltip(String tooltip) =>
      _channel.invokeMethod<void>('setTrayTooltip', {'tooltip': tooltip});

  Future<void> quit() => _channel.invokeMethod<void>('quit');

  // --- Solo Linux ---

  /// Texto seleccionado ahora mismo (selección PRIMARY), o `null`.
  Future<String?> readSelection() =>
      _channel.invokeMethod<String>('readSelection');

  /// `true` si el runner puede simular Ctrl+V (acceso a /dev/uinput).
  Future<bool> canPaste() async =>
      await _channel.invokeMethod<bool>('canPaste') ?? false;

  Future<bool> paste() async =>
      await _channel.invokeMethod<bool>('paste') ?? false;
}
