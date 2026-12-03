import 'atenea_mode.dart';
import 'rewrite_tone.dart';

/// Lo que el usuario pide: el texto capturado, el tono y si se reescribe
/// o se responde.
class RewriteRequestDto {
  const RewriteRequestDto({
    required this.text,
    required this.tone,
    this.mode = AteneaMode.reescribir,
  });

  final String text;
  final RewriteTone tone;
  final AteneaMode mode;
}
