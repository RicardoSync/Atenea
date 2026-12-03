import 'package:material_ui/material_ui.dart';

import '../../models/dto/rewrite_tone.dart';
import '../theme/atenea_theme.dart';
import 'brand.dart';

/// Icono de cada tono (los DTO no conocen la interfaz).
IconData toneIcon(RewriteTone tone) => switch (tone) {
  RewriteTone.profesional => Icons.business_center_outlined,
  RewriteTone.amigable => Icons.handshake_outlined,
  RewriteTone.simpatico => Icons.sentiment_satisfied_outlined,
  RewriteTone.auto => Icons.explore_outlined,
};

/// Una fila de tono: barra dorada a la izquierda cuando está activa.
class ToneTile extends StatelessWidget {
  const ToneTile({
    super.key,
    required this.tone,
    required this.shortcut,
    required this.selected,
    required this.loading,
    required this.onTap,
    required this.onHover,
  });

  final RewriteTone tone;
  final int shortcut;
  final bool selected;
  final bool loading;
  final VoidCallback onTap;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AteneaColors.ivory : AteneaColors.muted;
    return MouseRegion(
      onEnter: (_) => onHover(),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: selected ? AteneaColors.navyRaised : null,
            borderRadius: ateneaShape(8),
          ),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 20,
                color: selected ? AteneaColors.gold : Colors.transparent,
              ),
              const SizedBox(width: 13),
              Icon(
                toneIcon(tone),
                size: 19,
                color: selected ? AteneaColors.gold : AteneaColors.muted,
              ),
              const SizedBox(width: 14),
              Text(
                tone.label,
                style: TextStyle(
                  fontSize: 14,
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              const SizedBox(width: 10),
              if (selected)
                Text(
                  tone.description,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AteneaColors.muted,
                  ),
                ),
              const Spacer(),
              if (loading)
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: AteneaColors.gold,
                  ),
                )
              else
                KeyCap('$shortcut', highlighted: selected),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}
