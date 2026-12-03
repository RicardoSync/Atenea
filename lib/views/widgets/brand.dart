import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/atenea_theme.dart';

/// Icono y nombre de Atenea, tal como en `recursos/atenea-logo.svg`.
class AteneaBrand extends StatelessWidget {
  const AteneaBrand({super.key, this.subtitle});

  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Variante dorada: se distingue sobre el fondo marino.
        SvgPicture.asset('assets/brand/atenea-icono-oscuro.svg', width: 22),
        const SizedBox(width: 10),
        const Text(
          'ATENEA',
          style: TextStyle(
            fontSize: 13,
            letterSpacing: 4,
            fontWeight: FontWeight.w500,
            color: AteneaColors.ivory,
          ),
        ),
        if (subtitle != null) ...[
          Container(
            width: 1,
            height: 12,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: AteneaColors.line,
          ),
          Text(subtitle!, style: ateneaLabelStyle),
        ],
      ],
    );
  }
}

/// Tecla dibujada: `1`, `Esc`, `Win + Alt + A`…
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: ateneaShape(5),
        border: Border.all(
          color: highlighted ? AteneaColors.gold : AteneaColors.line,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: highlighted ? AteneaColors.gold : AteneaColors.muted,
        ),
      ),
    );
  }
}
