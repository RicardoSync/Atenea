import '../core/log.dart';
import '../models/dto/hotkey_dto.dart';
import '../services/native_bridge.dart';

/// Registra el atajo global que abre Atenea desde cualquier aplicación.
class HotkeyController {
  HotkeyController(this._bridge);

  final NativeBridge _bridge;

  /// Registra [hotkey]. Devuelve `false` si Windows lo rechazó
  /// (por ejemplo, porque otra aplicación ya lo usa).
  Future<bool> register(HotkeyDto hotkey) async {
    final ok = await _bridge.registerHotkey(
      modifiers: hotkey.modifiers,
      virtualKey: hotkey.virtualKey,
    );
    ateneaLog(
      ok
          ? 'atajo ${hotkey.label} registrado'
          : 'no se pudo registrar ${hotkey.label}: otra app lo usa',
    );
    return ok;
  }
}
