import 'package:material_ui/material_ui.dart';

/// Paleta tomada de `recursos/`: azul marino y dorado de la marca.
abstract final class AteneaColors {
  /// Azul marino de la marca (#14234B): fondo de la ventana.
  static const navy = Color(0xFF14234B);

  /// Un paso más claro que [navy]: filas activas y campos.
  static const navyRaised = Color(0xFF1C2E5C);

  /// Líneas divisorias y bordes.
  static const line = Color(0xFF2B3D6E);

  /// Dorado de la marca (#C9A54C): acento, nunca para bloques grandes.
  static const gold = Color(0xFFC9A54C);

  static const ivory = Color(0xFFF3EEE2);
  static const muted = Color(0xFF8C97B8);
  static const danger = Color(0xFFE8907E);
}

/// Forma de la marca: tres esquinas redondeadas y la inferior izquierda
/// recta, como el icono de Atenea.
BorderRadius ateneaShape(double radius) => BorderRadius.only(
  topLeft: Radius.circular(radius),
  topRight: Radius.circular(radius),
  bottomRight: Radius.circular(radius),
);

/// Rótulos en mayúsculas con espaciado amplio, eco del logotipo.
const ateneaLabelStyle = TextStyle(
  fontSize: 10.5,
  letterSpacing: 1.8,
  fontWeight: FontWeight.w600,
  color: AteneaColors.muted,
);

ThemeData buildAteneaTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'Segoe UI',
    scaffoldBackgroundColor: AteneaColors.navy,
    colorScheme: const ColorScheme.dark(
      primary: AteneaColors.gold,
      onPrimary: AteneaColors.navy,
      surface: AteneaColors.navy,
      onSurface: AteneaColors.ivory,
      error: AteneaColors.danger,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AteneaColors.ivory,
      displayColor: AteneaColors.ivory,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AteneaColors.gold,
      selectionColor: Color(0x55C9A54C),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AteneaColors.navyRaised,
      labelStyle: const TextStyle(color: AteneaColors.muted),
      floatingLabelStyle: const TextStyle(color: AteneaColors.gold),
      enabledBorder: OutlineInputBorder(
        borderRadius: ateneaShape(10),
        borderSide: const BorderSide(color: AteneaColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: ateneaShape(10),
        borderSide: const BorderSide(color: AteneaColors.gold),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AteneaColors.gold,
        foregroundColor: AteneaColors.navy,
        disabledBackgroundColor: AteneaColors.line,
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: ateneaShape(10)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          letterSpacing: 1.2,
        ),
      ),
    ),
  );
}
