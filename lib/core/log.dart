import 'package:flutter/foundation.dart';

/// Log con hora, visible en la consola de `flutter run`.
void ateneaLog(String message) {
  final t = DateTime.now().toIso8601String().substring(11, 23);
  debugPrint('Atenea $t: $message');
}
