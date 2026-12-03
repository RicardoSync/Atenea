/// Error con un mensaje apto para mostrarse al usuario en el launcher.
class AteneaException implements Exception {
  const AteneaException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// Saturación o fallo temporal del servidor: vale la pena reintentar
  /// con el modelo de respaldo.
  bool get isRetryable =>
      statusCode == 429 || (statusCode != null && statusCode! >= 500);

  @override
  String toString() => message;
}
