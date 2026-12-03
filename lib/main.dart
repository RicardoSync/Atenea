import 'package:material_ui/material_ui.dart';

import 'controllers/hotkey_controller.dart';
import 'controllers/launcher_controller.dart';
import 'controllers/tray_controller.dart';
import 'models/dao/clipboard_dao.dart';
import 'models/dao/config_dao.dart';
import 'models/dao/gemini_dao.dart';
import 'services/keyboard_service.dart';
import 'services/native_bridge.dart';
import 'services/window_service.dart';
import 'views/launcher_view.dart';
import 'views/theme/atenea_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final bridge = NativeBridge();
  final keyboard = KeyboardService(bridge);
  await keyboard.init();
  final launcher = LauncherController(
    configDao: ConfigDao(),
    geminiDao: GeminiDao(),
    clipboardDao: ClipboardDao(),
    keyboard: keyboard,
    window: WindowService(bridge),
  );
  await launcher.init();

  bridge
    ..on('hotkey', launcher.onHotkey)
    ..on('blur', launcher.onBlur);
  launcher.hotkeyRegistered = await HotkeyController(bridge)
      .register(launcher.config.parsedHotkey);

  runApp(AteneaApp(controller: launcher));

  await TrayController(bridge, launcher).init();

  // Primera vez sin API key: mostrar la configuración directamente.
  if (!launcher.config.hasApiKey) await launcher.openSetup();
}

class AteneaApp extends StatelessWidget {
  const AteneaApp({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Atenea',
      debugShowCheckedModeBanner: false,
      theme: buildAteneaTheme(),
      home: LauncherView(controller: controller),
    );
  }
}
