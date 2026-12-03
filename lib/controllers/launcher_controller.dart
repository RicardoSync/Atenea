import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/atenea_exception.dart';
import '../core/log.dart';
import '../models/dao/clipboard_dao.dart';
import '../models/dao/config_dao.dart';
import '../models/dao/gemini_dao.dart';
import '../models/dto/app_config_dto.dart';
import '../models/dto/atenea_mode.dart';
import '../models/dto/rewrite_request_dto.dart';
import '../models/dto/rewrite_tone.dart';
import '../services/keyboard_service.dart';
import '../services/window_service.dart';

enum LauncherStatus {
  /// Falta la API key: se muestra la pantalla de configuración.
  needsSetup,

  /// Esperando que el usuario elija un tono.
  ready,

  /// Consultando a la IA.
  loading,

  /// Algo falló; [LauncherController.error] tiene el mensaje.
  error,

  /// El resultado quedó en el portapapeles; se muestra un aviso breve
  /// antes de ocultar la ventana.
  copied,
}

/// De dónde salió el texto que se va a reescribir.
enum TextSource {
  /// Selección copiada con el atajo: el resultado se pega en su lugar.
  selection,

  /// Contenido previo del portapapeles: el resultado se pega igual, porque
  /// el atajo se pulsó desde una app.
  clipboard,

  /// Abierto desde la bandeja: no hay app a la que pegar; el resultado
  /// queda en el portapapeles.
  tray,
}

/// Orquesta el flujo completo de Atenea:
/// atajo → copiar selección → elegir modo y tono → IA → pegar resultado
/// (o dejarlo en el portapapeles al responder).
class LauncherController extends ChangeNotifier {
  LauncherController({
    required this._configDao,
    required this._geminiDao,
    required this._clipboardDao,
    required this._keyboard,
    required this._window,
  });

  final ConfigDao _configDao;
  final GeminiDao _geminiDao;
  final ClipboardDao _clipboardDao;
  final KeyboardService _keyboard;
  final WindowService _window;

  AppConfigDto _config = AppConfigDto.fromMap(const {});
  LauncherStatus _status = LauncherStatus.ready;
  String _text = '';
  TextSource _source = TextSource.selection;
  int _selectedIndex = 0;
  String? _error;
  RewriteTone? _activeTone;
  bool _busy = false;
  bool _hotkeyRegistered = true;
  AteneaMode _mode = AteneaMode.reescribir;
  Timer? _hideTimer;

  /// Cuánto se ve el aviso "copiado" antes de ocultar la ventana.
  static const copiedNoticeDuration = Duration(milliseconds: 1400);

  final tones = RewriteTone.values;

  AppConfigDto get config => _config;
  LauncherStatus get status => _status;
  String get text => _text;
  bool get hasText => _text.trim().isNotEmpty;
  TextSource get source => _source;
  int get selectedIndex => _selectedIndex;
  String? get error => _error;
  RewriteTone? get activeTone => _activeTone;
  String get hotkeyLabel => _config.parsedHotkey.label;
  bool get hotkeyRegistered => _hotkeyRegistered;
  AteneaMode get mode => _mode;

  /// Al responder, si no hay app de origen o si el sistema no deja simular
  /// Ctrl+V (Linux sin /dev/uinput), el resultado no se pega: solo queda en
  /// el portapapeles.
  bool get pastesResult =>
      _mode == AteneaMode.reescribir &&
      _source != TextSource.tray &&
      _keyboard.canPaste;

  Future<void> init() async {
    _config = await _configDao.load();
    _status = _config.hasApiKey
        ? LauncherStatus.ready
        : LauncherStatus.needsSetup;
    notifyListeners();
  }

  set hotkeyRegistered(bool value) {
    _hotkeyRegistered = value;
    notifyListeners();
  }

  /// Llamado por el atajo global.
  Future<void> onHotkey() async {
    ateneaLog('atajo recibido');
    if (_busy) return;
    if (await _window.isVisible()) {
      await dismiss();
      return;
    }
    _busy = true;
    try {
      if (_keyboard.readsSelectionDirectly) {
        // Linux (Wayland): solo la app con foco puede leer la selección,
        // así que primero se muestra Atenea y luego se lee el texto.
        _text = '';
        await _open();
        await _readSelection();
        notifyListeners();
      } else {
        _keyboard.rememberForegroundWindow();
        await _keyboard.waitForModifiersReleased();
        await _captureSelection();
        await _open();
      }
      ateneaLog(
        'texto capturado (${_source.name}, ${_text.length} caracteres)',
      );
    } finally {
      _busy = false;
    }
  }

  /// Llamado desde el icono de la bandeja: usa el portapapeles.
  Future<void> openFromTray() async {
    if (_busy || _status == LauncherStatus.loading) return;
    _text = await _clipboardDao.read() ?? '';
    _source = TextSource.tray;
    await _open();
  }

  Future<void> _open() async {
    _hideTimer?.cancel();
    _mode = AteneaMode.reescribir;
    _selectedIndex = 0;
    _error = null;
    _activeTone = null;
    _status = _config.hasApiKey
        ? LauncherStatus.ready
        : LauncherStatus.needsSetup;
    notifyListeners();
    await _window.showLauncher();
  }

  /// Copia la selección actual simulando Ctrl+C. Si no hay selección,
  /// usa el contenido previo del portapapeles.
  Future<void> _captureSelection() async {
    final previous = await _clipboardDao.read();
    await _clipboardDao.write(''); // marca para detectar el nuevo copiado
    await _keyboard.sendCopy();
    final copied = await _clipboardDao.waitForChange('');
    if (copied != null) {
      _text = copied;
      _source = TextSource.selection;
    } else {
      await _clipboardDao.write(previous ?? '');
      _text = previous ?? '';
      _source = TextSource.clipboard;
    }
  }

  /// Linux: usa el texto seleccionado (selección PRIMARY) o, si no hay,
  /// el contenido del portapapeles.
  Future<void> _readSelection() async {
    final selected = await _keyboard.readSelection();
    if (selected != null && selected.trim().isNotEmpty) {
      _text = selected;
      _source = TextSource.selection;
    } else {
      _text = await _clipboardDao.read() ?? '';
      _source = TextSource.clipboard;
    }
  }

  bool get _canChoose =>
      _status == LauncherStatus.ready || _status == LauncherStatus.error;

  /// Cambia entre Reescribir y Responder (Tab o clic).
  void setMode(AteneaMode mode) {
    if (!_canChoose || _mode == mode) return;
    _mode = mode;
    _error = null;
    if (_status == LauncherStatus.error) _status = LauncherStatus.ready;
    notifyListeners();
  }

  void toggleMode() => setMode(_mode.next);

  void moveSelection(int delta) {
    if (!_canChoose) return;
    _selectedIndex = (_selectedIndex + delta) % tones.length;
    if (_selectedIndex < 0) _selectedIndex += tones.length;
    notifyListeners();
  }

  void hover(int index) {
    if (_selectedIndex == index || !_canChoose) return;
    _selectedIndex = index;
    notifyListeners();
  }

  Future<void> confirmSelected() => rewriteWith(tones[_selectedIndex]);

  /// Reescribe (o responde) el texto con [tone]. Al reescribir desde una
  /// app pega el resultado; si no, lo deja en el portapapeles y avisa.
  Future<void> rewriteWith(RewriteTone tone) async {
    if (!_canChoose) return;
    if (!hasText) {
      _fail('No hay texto. Selecciona o copia un texto antes de abrir Atenea.');
      return;
    }
    _selectedIndex = tones.indexOf(tone);
    _activeTone = tone;
    _status = LauncherStatus.loading;
    _error = null;
    notifyListeners();

    try {
      final result = await _geminiDao.rewrite(
        RewriteRequestDto(text: _text, tone: tone, mode: _mode),
        _config,
      );
      await _clipboardDao.write(result.text);
      ateneaLog(
        '${_mode.label} ${tone.label} con ${result.model} '
        'en ${result.elapsed.inMilliseconds} ms',
      );
      _activeTone = null;
      if (pastesResult) {
        await _window.hideLauncher();
        await _keyboard.restoreForegroundWindow();
        await _keyboard.sendPaste();
        _status = LauncherStatus.ready;
        notifyListeners();
      } else {
        _status = LauncherStatus.copied;
        notifyListeners();
        _hideTimer?.cancel();
        _hideTimer = Timer(copiedNoticeDuration, () => unawaited(dismiss()));
      }
    } on AteneaException catch (e) {
      ateneaLog('error de IA: ${e.message}');
      _fail(e.message);
    } catch (e) {
      _fail('Error inesperado: $e');
    }
  }

  void _fail(String message) {
    _error = message;
    _status = LauncherStatus.error;
    _activeTone = null;
    notifyListeners();
  }

  /// Cierra el launcher sin cambiar nada y devuelve el foco.
  Future<void> dismiss() async {
    if (_status == LauncherStatus.loading) return;
    _hideTimer?.cancel();
    if (_status == LauncherStatus.copied) _status = LauncherStatus.ready;
    await _window.hideLauncher();
    if (_source != TextSource.tray) await _keyboard.restoreForegroundWindow();
  }

  /// Ventana perdió el foco (clic fuera): se oculta como un launcher.
  Future<void> onBlur() async {
    if (_status == LauncherStatus.loading ||
        _status == LauncherStatus.needsSetup) {
      return;
    }
    _hideTimer?.cancel();
    if (_status == LauncherStatus.copied) _status = LauncherStatus.ready;
    await _window.hideLauncher();
  }

  Future<void> saveApiKey(String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) return;
    _config = _config.copyWith(apiKey: key);
    await _configDao.saveValues({AppConfigDto.keyApiKey: key});
    _status = LauncherStatus.ready;
    _error = null;
    notifyListeners();
  }

  /// Abre la configuración (desde el launcher o desde la bandeja).
  Future<void> openSetup() async {
    _status = LauncherStatus.needsSetup;
    notifyListeners();
    if (!await _window.isVisible()) {
      _source = TextSource.tray;
      await _window.showLauncher();
    }
  }

  void closeSetup() {
    if (!_config.hasApiKey) return;
    _status = LauncherStatus.ready;
    notifyListeners();
  }

  Future<String> userEnvPath() async => (await _configDao.userEnvFile()).path;
}
