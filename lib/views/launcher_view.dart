import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/launcher_controller.dart';
import '../models/dto/atenea_mode.dart';
import 'setup_view.dart';
import 'theme/atenea_theme.dart';
import 'widgets/brand.dart';
import 'widgets/tone_tile.dart';

/// Ventana principal: texto capturado, modo (Reescribir/Responder) y tonos.
///
/// Teclado: ↑/↓ moverse, Enter aplicar, 1-4 elegir directo, Tab cambiar
/// de modo, Esc cerrar, Ctrl+, configuración.
class LauncherView extends StatelessWidget {
  const LauncherView({super.key, required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(border: Border.all(color: AteneaColors.line)),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (controller.status == LauncherStatus.needsSetup) {
              return SetupView(controller: controller);
            }
            return _LauncherBody(controller: controller);
          },
        ),
      ),
    );
  }
}

class _LauncherBody extends StatelessWidget {
  const _LauncherBody({required this.controller});

  final LauncherController controller;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (key == LogicalKeyboardKey.arrowDown) {
      controller.moveSelection(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      controller.moveSelection(-1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      controller.confirmSelected();
    } else if (key == LogicalKeyboardKey.tab) {
      controller.toggleMode();
    } else if (key == LogicalKeyboardKey.escape) {
      controller.dismiss();
    } else if (ctrl && key == LogicalKeyboardKey.comma) {
      controller.openSetup();
    } else {
      final digit = int.tryParse(event.character ?? '');
      if (digit != null && digit >= 1 && digit <= controller.tones.length) {
        controller.rewriteWith(controller.tones[digit - 1]);
      } else {
        return KeyEventResult.ignored;
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final loading = controller.status == LauncherStatus.loading;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(controller: controller, loading: loading),
          const Divider(height: 1, color: AteneaColors.line),
          _TextPreview(controller: controller),
          const Divider(height: 1, color: AteneaColors.line),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: Row(
                      children: [
                        const Text('TONO', style: ateneaLabelStyle),
                        const Spacer(),
                        _ModeSwitch(controller: controller),
                      ],
                    ),
                  ),
                  for (final (i, tone) in controller.tones.indexed)
                    ToneTile(
                      tone: tone,
                      shortcut: i + 1,
                      selected: controller.selectedIndex == i,
                      loading: loading && controller.activeTone == tone,
                      onTap: () => controller.rewriteWith(tone),
                      onHover: () => controller.hover(i),
                    ),
                ],
              ),
            ),
          ),
          _Footer(controller: controller),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.loading});

  final LauncherController controller;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
      child: Row(
        children: [
          const AteneaBrand(),
          const Spacer(),
          KeyCap(controller.hotkeyLabel),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Configuración (Ctrl + ,)',
            iconSize: 17,
            color: AteneaColors.muted,
            onPressed: loading ? null : controller.openSetup,
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
    );
  }
}

class _TextPreview extends StatelessWidget {
  const _TextPreview({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final empty = !controller.hasText;
    final label = switch (controller.source) {
      _ when empty => 'SIN TEXTO',
      _ when controller.mode == AteneaMode.responder => 'MENSAJE A RESPONDER',
      TextSource.selection => 'SELECCIÓN',
      TextSource.clipboard || TextSource.tray => 'PORTAPAPELES',
    };
    return Container(
      height: 84,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: ateneaLabelStyle),
              const Spacer(),
              if (!empty)
                Text(
                  '${controller.text.trim().length} caracteres',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AteneaColors.muted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            empty
                ? 'Selecciona o copia un texto y vuelve a abrir Atenea.'
                : controller.text.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: empty ? AteneaColors.muted : AteneaColors.ivory,
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (controller.status == LauncherStatus.error) {
      content = Row(
        children: [
          const Icon(Icons.error_outline, size: 15, color: AteneaColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              controller.error ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AteneaColors.danger),
            ),
          ),
        ],
      );
    } else if (controller.status == LauncherStatus.loading) {
      content = Text(
        '${controller.mode.verb} en tono '
        '${controller.activeTone?.label.toLowerCase()}',
        style: const TextStyle(fontSize: 12, color: AteneaColors.muted),
      );
    } else if (controller.status == LauncherStatus.copied) {
      final what = controller.mode == AteneaMode.responder
          ? 'Respuesta copiada'
          : 'Texto copiado';
      content = Row(
        children: [
          const Icon(Icons.check, size: 15, color: AteneaColors.gold),
          const SizedBox(width: 8),
          Text(
            '$what al portapapeles',
            style: const TextStyle(fontSize: 12, color: AteneaColors.ivory),
          ),
          const Spacer(),
          const KeyCap('Ctrl + V'),
          const SizedBox(width: 6),
          const Text(
            'para pegar',
            style: TextStyle(fontSize: 11, color: AteneaColors.muted),
          ),
        ],
      );
    } else {
      content = Row(
        children: [
          const _Hint(keys: '↑ ↓', action: 'mover'),
          const _Hint(keys: 'Enter', action: 'aplicar'),
          const _Hint(keys: 'Tab', action: 'modo'),
          const _Hint(keys: 'Esc', action: 'cerrar'),
          const Spacer(),
          if (!controller.pastesResult)
            const Flexible(
              child: Text(
                'Queda en el portapapeles',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: AteneaColors.muted),
              ),
            ),
        ],
      );
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AteneaColors.line)),
      ),
      alignment: Alignment.centerLeft,
      child: content,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.keys, required this.action});

  final String keys;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Row(
        children: [
          KeyCap(keys),
          const SizedBox(width: 6),
          Text(
            action,
            style: const TextStyle(fontSize: 11, color: AteneaColors.muted),
          ),
        ],
      ),
    );
  }
}

/// Selector Reescribir / Responder (clic o Tab).
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.controller});

  final LauncherController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: ateneaShape(6),
        border: Border.all(color: AteneaColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in AteneaMode.values)
            _ModeOption(
              mode: mode,
              selected: controller.mode == mode,
              onTap: () => controller.setMode(mode),
            ),
        ],
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AteneaMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AteneaColors.navyRaised : null,
            borderRadius: ateneaShape(4),
          ),
          child: Text(
            mode.label,
            style: TextStyle(
              fontSize: 11.5,
              color: selected ? AteneaColors.gold : AteneaColors.muted,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
