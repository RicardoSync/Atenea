/// Tonos de redacción que ofrece Atenea.
///
/// Cada tono sabe cómo se nombra ([label], [description]) y qué
/// instrucción recibe la IA ([instruction]).
enum RewriteTone {
  profesional(
    label: 'Profesional',
    description: 'Formal y directo',
    instruction:
        'Usa un tono profesional: formal, claro, cortés y directo. '
        'Sin coloquialismos y SIN emojis: elimina cualquier emoji del texto '
        'original. Apto para jefes, clientes o correo laboral.',
  ),
  amigable(
    label: 'Amigable',
    description: 'Cercano y cálido',
    instruction:
        'Usa un tono amigable: cercano, cálido y natural, como hablarle a un '
        'compañero o conocido. Puedes usar emojis si encajan con el mensaje.',
  ),
  simpatico(
    label: 'Simpático',
    description: 'Ligero y con humor',
    instruction:
        'Usa un tono simpático: divertido, ligero, con chispa y buena vibra. '
        'Puedes usar algunos emojis y expresiones coloquiales, sin exagerar.',
  ),
  auto(
    label: 'Auto',
    description: 'Según el contexto',
    instruction:
        'Analiza el contexto, la intención y el destinatario probable del texto '
        'y elige tú el tono más adecuado. Si es una conversación casual, mantén '
        'la naturalidad; si es laboral, sé profesional y no uses emojis.',
  );

  const RewriteTone({
    required this.label,
    required this.description,
    required this.instruction,
  });

  final String label;
  final String description;
  final String instruction;
}
