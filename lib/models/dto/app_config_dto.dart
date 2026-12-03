import 'hotkey_dto.dart';

/// Configuración de Atenea leída de los archivos `.env`.
class AppConfigDto {
  const AppConfigDto({
    required this.apiKey,
    required this.model,
    required this.fallbackModel,
    this.hotkey = HotkeyDto.defaultValue,
  });

  static const defaultModel = 'gemini-3.5-flash-lite';
  static const defaultFallbackModel = 'gemini-3.5-flash';

  static const keyApiKey = 'GEMINI_API_KEY';
  static const keyModel = 'GEMINI_MODEL';
  static const keyFallbackModel = 'GEMINI_FALLBACK_MODEL';
  static const keyHotkey = 'ATENEA_HOTKEY';

  final String apiKey;
  final String model;

  /// Se usa si [model] responde saturado (429/5xx). Vacío = sin respaldo.
  final String fallbackModel;

  /// Atajo global como texto, p. ej. `win+alt+a`.
  final String hotkey;

  HotkeyDto get parsedHotkey => HotkeyDto.parseOrDefault(hotkey);

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  factory AppConfigDto.fromMap(Map<String, String> env) {
    String read(String key, String fallback) {
      final value = env[key]?.trim() ?? '';
      return value.isEmpty ? fallback : value;
    }

    return AppConfigDto(
      apiKey: read(keyApiKey, ''),
      model: read(keyModel, defaultModel),
      fallbackModel: read(keyFallbackModel, defaultFallbackModel),
      hotkey: read(keyHotkey, HotkeyDto.defaultValue),
    );
  }

  Map<String, String> toMap() => {
    keyApiKey: apiKey,
    keyModel: model,
    keyFallbackModel: fallbackModel,
    keyHotkey: hotkey,
  };

  AppConfigDto copyWith({
    String? apiKey,
    String? model,
    String? fallbackModel,
  }) {
    return AppConfigDto(
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      fallbackModel: fallbackModel ?? this.fallbackModel,
      hotkey: hotkey,
    );
  }
}
