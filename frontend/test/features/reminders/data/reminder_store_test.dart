import 'dart:convert';

import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const key = SharedPreferencesReminderStore.key;
  const store = SharedPreferencesReminderStore();

  test('the key is versioned', () {
    expect(key, 'azm.reminders.v1');
  });

  test('round-trips a document', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final document = ReminderDocument(
      reminders: <Reminder>[
        Reminder(id: 'r1', minuteOfDay: 1080, weekdays: <int>[6, 1, 3]),
      ],
      lastTrainedOn: const LocalDate(2026, 10, 20),
      offerShown: true,
      permissionAsked: true,
      completedWorkouts: 2,
      lastCompletedSessionId: 's-2',
    );
    await store.write(document);
    final read = await store.read();
    expect(read.unreadable, isFalse);
    expect(read.document.reminders.single.weekdays, <int>[1, 3, 6]);
    expect(read.document.lastTrainedOn, const LocalDate(2026, 10, 20));
    expect(read.document.offerShown, isTrue);
    expect(read.document.permissionAsked, isTrue);
    expect(read.document.completedWorkouts, 2);
    expect(read.document.lastCompletedSessionId, 's-2');
    final stored = jsonDecode(
      (await SharedPreferences.getInstance()).getString(key)!,
    ) as Map<String, Object?>;
    expect(stored['version'], 1);
  });

  test('a missing key is an empty, readable document', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final read = await store.read();
    expect(read.unreadable, isFalse);
    expect(read.document.reminders, isEmpty);
  });

  for (final entry in <String, Object>{
    'not JSON': '{oops',
    'unknown version': jsonEncode(<String, Object>{
      'version': 2,
      'reminders': <Object>[],
    }),
    'bad minute': jsonEncode(<String, Object>{
      'version': 1,
      'reminders': <Object>[
        <String, Object>{
          'id': 'r1',
          'minuteOfDay': 1440,
          'weekdays': <int>[1],
          'enabled': true,
        },
      ],
    }),
    'six reminders': jsonEncode(<String, Object>{
      'version': 1,
      'reminders': <Object>[
        for (var i = 0; i < 6; i++)
          <String, Object>{
            'id': 'r$i',
            'minuteOfDay': 60 * i,
            'weekdays': <int>[i + 1],
            'enabled': true,
          },
      ],
    }),
    'wrong type': 42,
  }.entries) {
    test(
      'a corrupt document (${entry.key}) reads as empty and is kept',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          key: entry.value,
        });
        final read = await store.read();
        expect(read.unreadable, isTrue);
        expect(read.document.reminders, isEmpty);
        // Reading never overwrites it.
        expect((await SharedPreferences.getInstance()).get(key), entry.value);
      },
    );
  }

  test('clear deletes the key', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      key: '{"version":1,"reminders":[]}',
      'azm.other': 'kept',
    });
    await store.clear();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.containsKey(key), isFalse);
    expect(preferences.getString('azm.other'), 'kept');
  });
}
