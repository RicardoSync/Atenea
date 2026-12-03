import '../services/native_bridge.dart';
import 'launcher_controller.dart';

/// Acciones del icono de la bandeja: abrir, configurar y salir.
class TrayController {
  TrayController(this._bridge, this._launcher);

  final NativeBridge _bridge;
  final LauncherController _launcher;

  Future<void> init() async {
    _bridge
      ..on('trayOpen', _launcher.openFromTray)
      ..on('traySettings', _launcher.openSetup)
      ..on('trayQuit', _bridge.quit);
    await _bridge.setTrayTooltip(
      _launcher.hotkeyRegistered
          ? 'Atenea · ${_launcher.hotkeyLabel}'
          : 'Atenea · el atajo ${_launcher.hotkeyLabel} no está disponible',
    );
  }
}
