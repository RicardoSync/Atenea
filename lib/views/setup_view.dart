import 'package:material_ui/material_ui.dart';

import '../controllers/launcher_controller.dart';
import 'theme/atenea_theme.dart';
import 'widgets/brand.dart';

/// Pide la API key de Google AI Studio y la guarda en el `.env` del usuario.
class SetupView extends StatefulWidget {
  const SetupView({super.key, required this.controller});

  final LauncherController controller;

  @override
  State<SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<SetupView> {
  final _keyField = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _envPath;

  @override
  void initState() {
    super.initState();
    _keyField.text = widget.controller.config.apiKey;
    widget.controller.userEnvPath().then((p) {
      if (mounted) setState(() => _envPath = p);
    });
  }

  @override
  void dispose() {
    _keyField.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_keyField.text.trim().isEmpty) return;
    setState(() => _saving = true);
    await widget.controller.saveApiKey(_keyField.text);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final config = controller.config;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
          child: Row(
            children: [
              const AteneaBrand(subtitle: 'CONFIGURACIÓN'),
              const Spacer(),
              if (config.hasApiKey)
                IconButton(
                  tooltip: 'Volver',
                  iconSize: 17,
                  color: AteneaColors.muted,
                  onPressed: controller.closeSetup,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: AteneaColors.line),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'API KEY DE GOOGLE AI STUDIO',
                  style: ateneaLabelStyle,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _keyField,
                  autofocus: true,
                  obscureText: _obscure,
                  onSubmitted: (_) => _save(),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Pega tu key aquí',
                    hintStyle: const TextStyle(color: AteneaColors.muted),
                    prefixIcon: const Icon(
                      Icons.key_outlined,
                      size: 18,
                      color: AteneaColors.muted,
                    ),
                    suffixIcon: IconButton(
                      iconSize: 18,
                      color: AteneaColors.muted,
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Se guarda solo en este equipo. Consíguela en aistudio.google.com/apikey',
                  style: TextStyle(fontSize: 11.5, color: AteneaColors.muted),
                ),
                const SizedBox(height: 20),
                _InfoRow(
                  label: 'ATAJO',
                  value: controller.hotkeyLabel,
                  warning: controller.hotkeyRegistered ? null : 'No disponible: otra app lo usa. Cámbialo con ATENEA_HOTKEY.',
                ),
                _InfoRow(label: 'MODELO', value: config.model),
                _InfoRow(label: 'RESPALDO', value: config.fallbackModel),
                if (_envPath != null)
                  _InfoRow(label: 'ARCHIVO', value: _envPath!),
                const Spacer(),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'GUARDANDO' : 'GUARDAR'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.warning});

  final String label;
  final String value;
  final String? warning;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: ateneaLabelStyle)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AteneaColors.ivory,
                  ),
                ),
                if (warning != null)
                  Text(
                    warning!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AteneaColors.danger,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
