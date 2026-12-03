/// Respuesta de la IA ya limpia, lista para pegar.
class RewriteResultDto {
  const RewriteResultDto({
    required this.text,
    required this.model,
    required this.elapsed,
  });

  final String text;

  /// Modelo que respondió (puede ser el de respaldo).
  final String model;

  final Duration elapsed;
}
