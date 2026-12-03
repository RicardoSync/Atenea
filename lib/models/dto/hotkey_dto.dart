/// Atajo global escrito como texto, p. ej. `win+alt+a` o `ctrl+alt+shift+r`.
///
/// Guarda los valores que espera `RegisterHotKey` de Windows: [modifiers]
/// (MOD_ALT, MOD_CONTROL, MOD_SHIFT, MOD_WIN) y [virtualKey] (código VK).
class HotkeyDto {
  const HotkeyDto._(this.modifiers, this.virtualKey, this.keyName);

  /// Win + Alt + A: libre en Windows, no choca con el cambio de idioma
  /// (Ctrl+Shift / Alt+Shift) ni con AltGr (Ctrl+Alt) en teclados en español.
  static const defaultValue = 'win+alt+a';

  static const modAlt = 0x1;
  static const modControl = 0x2;
  static const modShift = 0x4;
  static const modWin = 0x8;

  final int modifiers;
  final int virtualKey;
  final String keyName;

  static const _modifierNames = {
    'ctrl': modControl,
    'control': modControl,
    'shift': modShift,
    'alt': modAlt,
    'win': modWin,
    'meta': modWin,
    'super': modWin,
  };

  static int? _virtualKey(String name) {
    if (RegExp(r'^[a-z]$').hasMatch(name)) {
      return name.toUpperCase().codeUnitAt(0); // VK_A..VK_Z = 'A'..'Z'
    }
    if (RegExp(r'^[0-9]$').hasMatch(name)) return name.codeUnitAt(0);
    final f = RegExp(r'^f([1-9]|1[0-2])$').firstMatch(name);
    if (f != null) return 0x6F + int.parse(f.group(1)!); // VK_F1 = 0x70
    if (name == 'space' || name == 'espacio') return 0x20;
    return null;
  }

  /// Devuelve `null` si el texto no es un atajo válido.
  static HotkeyDto? tryParse(String value) {
    final parts = value
        .toLowerCase()
        .split('+')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length < 2) return null; // un atajo global necesita modificador
    var mods = 0;
    for (final name in parts.sublist(0, parts.length - 1)) {
      final mod = _modifierNames[name];
      if (mod == null) return null;
      mods |= mod;
    }
    final keyName = parts.last;
    final vk = _virtualKey(keyName);
    if (vk == null) return null;
    return HotkeyDto._(mods, vk, keyName);
  }

  static HotkeyDto parseOrDefault(String value) =>
      tryParse(value) ?? tryParse(defaultValue)!;

  /// El atajo en el formato de GNOME (gsettings), p. ej. `<Super><Alt>a`.
  /// Lo usa el runner de Linux para crear el atajo propio de Atenea.
  String get gnomeAccelerator {
    final mods = [
      if (modifiers & modControl != 0) '<Primary>',
      if (modifiers & modWin != 0) '<Super>',
      if (modifiers & modAlt != 0) '<Alt>',
      if (modifiers & modShift != 0) '<Shift>',
    ].join();
    final key = switch (keyName) {
      'space' || 'espacio' => 'space',
      _ when keyName.startsWith('f') => keyName.toUpperCase(), // F1..F12
      _ => keyName,
    };
    return '$mods$key';
  }

  /// Texto para mostrar, p. ej. `Win + Alt + A`.
  String get label {
    final names = [
      if (modifiers & modControl != 0) 'Ctrl',
      if (modifiers & modWin != 0) 'Win',
      if (modifiers & modAlt != 0) 'Alt',
      if (modifiers & modShift != 0) 'Shift',
    ];
    final keyLabel = keyName == 'space' || keyName == 'espacio'
        ? 'Espacio'
        : keyName.toUpperCase();
    return [...names, keyLabel].join(' + ');
  }
}
