import 'dart:convert';

import 'package:atenea/core/atenea_exception.dart';
import 'package:atenea/models/dao/config_dao.dart';
import 'package:atenea/models/dao/gemini_dao.dart';
import 'package:atenea/models/dto/app_config_dto.dart';
import 'package:atenea/models/dto/atenea_mode.dart';
import 'package:atenea/models/dto/hotkey_dto.dart';
import 'package:atenea/models/dto/rewrite_request_dto.dart';
import 'package:atenea/models/dto/rewrite_tone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('ConfigDao.parse', () {
    test('lee claves, comillas, comentarios y export', () {
      final env = ConfigDao.parse('''
# comentario
GEMINI_API_KEY=abc123
export GEMINI_MODEL="modelo-x"
GEMINI_FALLBACK_MODEL=modelo-y # respaldo
LINEA_INVALIDA
''');
      expect(env['GEMINI_API_KEY'], 'abc123');
      expect(env['GEMINI_MODEL'], 'modelo-x');
      expect(env['GEMINI_FALLBACK_MODEL'], 'modelo-y');
      expect(env.containsKey('LINEA_INVALIDA'), isFalse);
    });
  });

  group('AppConfigDto', () {
    test('usa modelos por defecto si faltan', () {
      final config = AppConfigDto.fromMap({'GEMINI_API_KEY': 'k'});
      expect(config.hasApiKey, isTrue);
      expect(config.model, AppConfigDto.defaultModel);
      expect(config.fallbackModel, AppConfigDto.defaultFallbackModel);
    });

    test('sin key no está configurado', () {
      expect(AppConfigDto.fromMap(const {}).hasApiKey, isFalse);
    });
  });

  group('HotkeyDto', () {
    test('interpreta win+alt+a', () {
      final h = HotkeyDto.tryParse(' Win + ALT + a ')!;
      expect(h.virtualKey, 0x41); // VK_A
      expect(h.modifiers, HotkeyDto.modWin | HotkeyDto.modAlt);
      expect(h.label, 'Win + Alt + A');
    });

    test('traduce F-keys, dígitos y espacio a códigos VK', () {
      expect(HotkeyDto.tryParse('ctrl+f1')!.virtualKey, 0x70);
      expect(HotkeyDto.tryParse('ctrl+f12')!.virtualKey, 0x7B);
      expect(HotkeyDto.tryParse('alt+7')!.virtualKey, 0x37);
      expect(HotkeyDto.tryParse('ctrl+space')!.virtualKey, 0x20);
    });

    test('genera el acelerador de GNOME para Linux', () {
      expect(HotkeyDto.tryParse('win+alt+a')!.gnomeAccelerator, '<Super><Alt>a');
      expect(
        HotkeyDto.tryParse('ctrl+shift+space')!.gnomeAccelerator,
        '<Primary><Shift>space',
      );
      expect(HotkeyDto.tryParse('alt+f5')!.gnomeAccelerator, '<Alt>F5');
      expect(HotkeyDto.tryParse('ctrl+alt+7')!.gnomeAccelerator, '<Primary><Alt>7');
    });

    test('rechaza atajos sin modificador o con teclas desconocidas', () {
      expect(HotkeyDto.tryParse('a'), isNull);
      expect(HotkeyDto.tryParse('ctrl+enter'), isNull);
      expect(HotkeyDto.tryParse('hyper+a'), isNull);
    });

    test('config usa el atajo por defecto si el valor es inválido', () {
      final config = AppConfigDto.fromMap({'ATENEA_HOTKEY': 'basura'});
      expect(config.parsedHotkey.label, 'Win + Alt + A');
      expect(
        AppConfigDto.fromMap({'ATENEA_HOTKEY': 'ctrl+shift+space'})
            .parsedHotkey
            .label,
        'Ctrl + Shift + Espacio',
      );
    });
  });

  group('GeminiDao', () {
    const config = AppConfigDto(
      apiKey: 'test-key',
      model: 'principal',
      fallbackModel: 'respaldo',
    );
    const request = RewriteRequestDto(
      text: 'oye manda lo del reporte',
      tone: RewriteTone.profesional,
    );

    http.Response ok(String text) => http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': text},
                ],
              },
            },
          ],
        }),
      ),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    test('envía key, tono y texto; limpia comillas envolventes', () async {
      late http.Request sent;
      final dao = GeminiDao(
        client: MockClient((req) async {
          sent = req;
          return ok('"Por favor, envíe el reporte."');
        }),
      );

      final result = await dao.rewrite(request, config);

      expect(result.text, 'Por favor, envíe el reporte.');
      expect(result.model, 'principal');
      expect(sent.headers['x-goog-api-key'], 'test-key');
      expect(sent.url.path, endsWith('/models/principal:generateContent'));
      final body = jsonDecode(sent.body) as Map;
      expect(jsonEncode(body['systemInstruction']), contains('profesional'));
      expect(
        jsonEncode(body['contents']),
        contains('oye manda lo del reporte'),
      );
    });

    test('en modo responder pide una respuesta, no una reescritura', () async {
      late http.Request sent;
      final dao = GeminiDao(
        client: MockClient((req) async {
          sent = req;
          return ok('Claro, hoy te deposito.');
        }),
      );

      final result = await dao.rewrite(
        const RewriteRequestDto(
          text: 'oye ya paso el dia 5 y no me has depositado',
          tone: RewriteTone.amigable,
          mode: AteneaMode.responder,
        ),
        config,
      );

      expect(result.text, 'Claro, hoy te deposito.');
      final system = jsonEncode(
        (jsonDecode(sent.body) as Map)['systemInstruction'],
      );
      expect(system, contains('RECIBIÓ'));
      expect(system, contains('amigable'));
      expect(system, isNot(contains('reescribe el texto')));
    });

    test('Tab alterna entre modos', () {
      expect(AteneaMode.reescribir.next, AteneaMode.responder);
      expect(AteneaMode.responder.next, AteneaMode.reescribir);
    });

    test('usa el modelo de respaldo si el principal está saturado', () async {
      final calls = <String>[];
      final dao = GeminiDao(
        client: MockClient((req) async {
          calls.add(req.url.path);
          if (req.url.path.contains('principal')) {
            return http.Response('{"error":{"message":"high demand"}}', 503);
          }
          return ok('Hola');
        }),
      );

      final result = await dao.rewrite(request, config);

      expect(result.model, 'respaldo');
      expect(calls, hasLength(2));
    });

    test('API key inválida no reintenta y da mensaje claro', () async {
      var calls = 0;
      final dao = GeminiDao(
        client: MockClient((req) async {
          calls++;
          return http.Response('{"error":{"message":"denied"}}', 403);
        }),
      );

      await expectLater(
        dao.rewrite(request, config),
        throwsA(
          isA<AteneaException>().having(
            (e) => e.message,
            'message',
            contains('API key'),
          ),
        ),
      );
      expect(calls, 1);
    });
  });
}
