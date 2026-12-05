import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SEC1 / S19-F20: discarding an unreadable stored workout never echoes the
/// stored JSON into the log. The line is debug-only as well (`kDebugMode`),
/// which a test process, always a debug build, cannot switch off.
void main() {
  const marker = 'SEC1-PRIVATE-MARKER';

  late List<String> lines;
  late DebugPrintCallback original;

  setUp(() {
    lines = <String>[];
    original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) lines.add(message);
    };
  });
  tearDown(() => debugPrint = original);

  for (final entry in <String, String>{
    'malformed JSON (FormatException)': '{"notes": "$marker", ',
    'a non-object document (FormatException)': '["$marker"]',
    'a wrong field type (TypeError)':
        '{"schema_version": 1, "client_session_id": 7, "notes": "$marker"}',
  }.entries) {
    test('${entry.key}: dropped, and logged without its content', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SharedPreferencesWorkoutSessionStore.key: entry.value,
      });

      final session = await const SharedPreferencesWorkoutSessionStore().load();

      expect(session, isNull);
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.containsKey(SharedPreferencesWorkoutSessionStore.key),
        isFalse,
      );
      expect(lines, isNotEmpty, reason: 'the loss is still reported');
      for (final line in lines) {
        expect(line, isNot(contains(marker)));
        expect(line, isNot(contains('{')));
      }
    });
  }
}
