import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../core/atenea_exception.dart';
import '../dto/app_config_dto.dart';
import '../dto/atenea_mode.dart';
import '../dto/rewrite_request_dto.dart';
import '../dto/rewrite_result_dto.dart';

/// Acceso a la API de Google AI Studio (Gemini) para reescribir textos.
class GeminiDao {
  GeminiDao({http.Client? client}) : _client = client ?? http.Client();

  static const _baseUrl = 'https://generativelanguage.googleapis.com/v1beta';
  static const _timeout = Duration(seconds: 30);

  final http.Client _client;

  /// Reescribe con el modelo principal; si está saturado (429/5xx) o no
  /// responde a tiempo, reintenta una vez con el modelo de respaldo.
  Future<RewriteResultDto> rewrite(
    RewriteRequestDto request,
    AppConfigDto config,
  ) async {
    if (!config.hasApiKey) {
      throw const AteneaException('Falta la API key de Google AI Studio.');
    }
    final stopwatch = Stopwatch()..start();
    try {
      final text = await _generate(config.model, request, config.apiKey);
      return RewriteResultDto(
        text: text,
        model: config.model,
        elapsed: stopwatch.elapsed,
      );
    } on AteneaException catch (e) {
      final canFallBack =
          e.isRetryable &&
          config.fallbackModel.isNotEmpty &&
          config.fallbackModel != config.model;
      if (!canFallBack) rethrow;
      final text = await _generate(
        config.fallbackModel,
        request,
        config.apiKey,
      );
      return RewriteResultDto(
        text: text,
        model: config.fallbackModel,
        elapsed: stopwatch.elapsed,
      );
    }
  }

  Future<String> _generate(
    String model,
    RewriteRequestDto request,
    String apiKey,
  ) async {
    final uri = Uri.parse('$_baseUrl/models/$model:generateContent');
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': _systemPrompt(request)},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': request.text},
          ],
        },
      ],
      'generationConfig': {'temperature': 0.7},
    });

    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: body,
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const AteneaException(
        'La IA tardó demasiado en responder.',
        statusCode: 504,
      );
    } on SocketException {
      throw const AteneaException('Sin conexión a internet.');
    } on http.ClientException catch (e) {
      throw AteneaException('Error de red: ${e.message}');
    }

    final json = _decode(response.body);
    if (response.statusCode != 200) {
      throw AteneaException(
        _errorMessage(response.statusCode, json),
        statusCode: response.statusCode,
      );
    }
    return _extractText(json);
  }

  String _systemPrompt(RewriteRequestDto request) {
    return switch (request.mode) {
      AteneaMode.reescribir => _rewritePrompt(request),
      AteneaMode.responder => _replyPrompt(request),
    };
  }

  String _replyPrompt(RewriteRequestDto request) {
    return '''
Eres Atenea, una asistente que ayuda a contestar mensajes (por ejemplo de WhatsApp o correo).

Tarea: el usuario RECIBIÓ el mensaje que te da. Redacta la respuesta que el
usuario enviaría, escrita en primera persona como si fuera él.
Tono: ${request.tone.instruction}

Reglas:
- Responde en el MISMO idioma del mensaje recibido.
- Atiende lo que el mensaje pide o pregunta; si es una conversación copiada
  con varios mensajes, responde al último mensaje dirigido al usuario.
- NO inventes datos concretos (montos, fechas, horas, compromisos, motivos)
  que no estén en el mensaje; si hacen falta, redacta de forma general.
- Sé breve y natural, como un mensaje real; sin firma ni saludo de correo
  salvo que el mensaje recibido sea un correo formal.
- Devuelve ÚNICAMENTE el texto de la respuesta: sin comillas, sin
  explicaciones, sin títulos ni opciones alternativas.''';
  }

  String _rewritePrompt(RewriteRequestDto request) {
    return '''
Eres Atenea, una asistente que reescribe mensajes (por ejemplo de WhatsApp o correo).

Tarea: reescribe el texto que te da el usuario.
Tono: ${request.tone.instruction}

Reglas:
- Conserva el significado, la intención y los datos (nombres, cifras, fechas, links).
- Responde en el MISMO idioma del texto original.
- Corrige ortografía, gramática y puntuación.
- Si el texto es una conversación copiada con varios mensajes, reescribe solo
  el contenido como un único mensaje coherente, sin nombres ni horas de chat.
- Devuelve ÚNICAMENTE el texto reescrito: sin comillas, sin explicaciones,
  sin títulos ni opciones alternativas.''';
  }

  Map<String, dynamic> _decode(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : {};
    } on FormatException {
      return {};
    }
  }

  String _errorMessage(int status, Map<String, dynamic> json) {
    final apiMessage = (json['error'] as Map?)?['message']?.toString();
    return switch (status) {
      400 when (apiMessage ?? '').toLowerCase().contains('api key') =>
        'La API key no es válida.',
      401 || 403 => 'La API key no es válida o no tiene permisos.',
      404 => 'El modelo configurado no existe. Revisa GEMINI_MODEL.',
      429 => 'Límite de uso alcanzado. Intenta en un momento.',
      >= 500 => 'La IA está saturada. Intenta de nuevo.',
      _ => apiMessage ?? 'Error inesperado de la IA ($status).',
    };
  }

  String _extractText(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      final reason = (json['promptFeedback'] as Map?)?['blockReason'];
      throw AteneaException(
        reason != null
            ? 'La IA bloqueó el texto ($reason).'
            : 'La IA no devolvió respuesta.',
      );
    }
    final parts =
        ((candidates.first as Map)['content'] as Map?)?['parts'] as List?;
    final text = (parts ?? const [])
        .whereType<Map>()
        .where((p) => p['thought'] != true)
        .map((p) => p['text'])
        .whereType<String>()
        .join()
        .trim();
    if (text.isEmpty) {
      throw const AteneaException('La IA devolvió una respuesta vacía.');
    }
    return _stripWrappingQuotes(text);
  }

  /// A veces el modelo envuelve todo en comillas pese a la instrucción.
  String _stripWrappingQuotes(String text) {
    const pairs = {'"': '"', '“': '”', '«': '»'};
    for (final MapEntry(key: open, value: close) in pairs.entries) {
      if (text.length > 2 &&
          text.startsWith(open) &&
          text.endsWith(close) &&
          !text.substring(1, text.length - 1).contains(open)) {
        return text.substring(1, text.length - 1).trim();
      }
    }
    return text;
  }

  void dispose() => _client.close();
}
