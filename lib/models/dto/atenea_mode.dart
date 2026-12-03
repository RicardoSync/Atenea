/// Qué hace Atenea con el texto capturado.
enum AteneaMode {
  /// Reescribe el texto del usuario y lo pega en su lugar.
  reescribir(label: 'Reescribir', verb: 'Reescribiendo'),

  /// Redacta la respuesta a un mensaje recibido y la deja en el
  /// portapapeles (el texto seleccionado no es del usuario: no se reemplaza).
  responder(label: 'Responder', verb: 'Redactando respuesta');

  const AteneaMode({required this.label, required this.verb});

  final String label;

  /// Para el pie mientras la IA trabaja, p. ej. "Reescribiendo en tono…".
  final String verb;

  AteneaMode get next => values[(index + 1) % values.length];
}
