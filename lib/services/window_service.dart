import '../core/log.dart';
import 'native_bridge.dart';

/// Muestra y oculta la ventana del launcher (centrada, siempre encima).
class WindowService {
  WindowService(this._bridge);

  final NativeBridge _bridge;

  Future<bool> isVisible() => _bridge.isVisible();

  Future<void> showLauncher() async {
    final visible = await _bridge.show();
    ateneaLog('show -> visible=$visible');
  }

  Future<void> hideLauncher() async {
    ateneaLog('hide');
    await _bridge.hide();
  }
}
