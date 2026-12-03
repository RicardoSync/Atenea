import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../dto/app_config_dto.dart';

/// Lee y guarda la configuración local (API key, modelos) en archivos `.env`.
///
/// Busca `.env` en tres lugares y los combina; el de más abajo gana:
///   1. Carpeta actual (desarrollo: la raíz del proyecto con `flutter run`).
///   2. Junto al ejecutable (instalación portable).
///   3. Carpeta de datos del usuario (lo que se guarda desde la app).
///      Windows: %APPDATA%\com.escobedo\atenea\.env
class ConfigDao {
  static const _fileName = '.env';

  Future<File> userEnvFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  Future<List<File>> _candidateFiles() async {
    final sep = Platform.pathSeparator;
    return [
      File('${Directory.current.path}$sep$_fileName'),
      File('${File(Platform.resolvedExecutable).parent.path}$sep$_fileName'),
      await userEnvFile(),
    ];
  }

  Future<AppConfigDto> load() async {
    final merged = <String, String>{};
    final seen = <String>{};
    for (final file in await _candidateFiles()) {
      if (!seen.add(file.absolute.path.toLowerCase())) continue;
      if (await file.exists()) {
        merged.addAll(parse(await file.readAsString()));
      }
    }
    return AppConfigDto.fromMap(merged);
  }

  /// Guarda [values] en el `.env` de la carpeta de datos del usuario,
  /// conservando cualquier otra variable que ya hubiera en ese archivo.
  Future<void> saveValues(Map<String, String> values) async {
    final file = await userEnvFile();
    await file.parent.create(recursive: true);
    final current = await file.exists()
        ? parse(await file.readAsString())
        : <String, String>{};
    current.addAll(values);
    final content = current.entries
        .map((e) => '${e.key}=${e.value}')
        .join('\n');
    await file.writeAsString('$content\n', flush: true);
  }

  /// Parser mínimo de `.env`: `CLAVE=valor`, comentarios con `#`,
  /// comillas opcionales y prefijo `export` opcional.
  static Map<String, String> parse(String source) {
    final result = <String, String>{};
    for (var line in source.split(RegExp(r'\r?\n'))) {
      line = line.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('export ')) line = line.substring(7).trim();
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      var value = line.substring(eq + 1).trim();
      final quoted =
          value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")));
      if (quoted) {
        value = value.substring(1, value.length - 1);
      } else {
        final hash = value.indexOf(' #');
        if (hash >= 0) value = value.substring(0, hash).trim();
      }
      result[key] = value;
    }
    return result;
  }
}
