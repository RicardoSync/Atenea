import 'package:flutter/services.dart';

/// Lectura y escritura del portapapeles del sistema.
class ClipboardDao {
  Future<String?> read() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    return data?.text;
  }

  Future<void> write(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  /// Espera a que el portapapeles cambie respecto a [previous]
  /// (por ejemplo, tras simular Ctrl+C). Devuelve `null` si no cambió.
  Future<String?> waitForChange(
    String? previous, {
    Duration timeout = const Duration(milliseconds: 700),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final current = await read();
      if (current != null && current.isNotEmpty && current != previous) {
        return current;
      }
    }
    return null;
  }
}
