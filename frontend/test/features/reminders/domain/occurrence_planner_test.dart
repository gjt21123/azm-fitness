import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_test_support.dart';

void main() {
  ensureTimeZones();

  final riyadh = TzWallClock('Asia/Riyadh');
  // Wednesday 2026-10-21 12:00 in Riyadh (UTC+3).
  final now = DateTime.utc(2026, 10, 21, 9);

  Reminder reminder(
    String id,
    int hour,
    List<int> days, {
    int minute = 0,
    bool enabled = true,
  }) => Reminder(
    id: id,
    minuteOfDay: hour * 60 + minute,
    weekdays: days,
    enabled: enabled,
  );

  group('planOccurrences', () {
    test('expands weekdays over 28 days and drops the past', () {
      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 18, <int>[3]),
        ], // Wednesdays
        now: now,
        clock: riyadh,
      );
      expect(plan, hasLength(4));
      expect(plan.first.at, DateTime.utc(2026, 10, 21, 15)); // today 18:00
      expect(
        plan.map((p) => riyadh.wallClockOf(p.at).date.weekday).toSet(),
        <int>{3},
      );
      expect(plan.last.at, DateTime.utc(2026, 11, 11, 15));

      final morning = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 8, <int>[3]),
        ],
        now: now,
        clock: riyadh,
      );
      // 08:00 today is already past at 12:00.
      expect(morning.first.at, DateTime.utc(2026, 10, 28, 5));
      expect(morning, hasLength(3));
    });

    test('skips disabled reminders', () {
      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 18, <int>[1, 2, 3, 4, 5, 6, 7], enabled: false),
        ],
        now: now,
        clock: riyadh,
      );
      expect(plan, isEmpty);
    });

    test('drops today after lastTrainedOn', () {
      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 18, <int>[1, 2, 3, 4, 5, 6, 7]),
        ],
        now: now,
        clock: riyadh,
        lastTrainedOn: const LocalDate(2026, 10, 21),
      );
      expect(
        riyadh.wallClockOf(plan.first.at).date,
        const LocalDate(2026, 10, 22),
      );
      expect(plan, hasLength(27));
    });

    test('caps any one local day at three occurrences', () {
      final plan = planOccurrences(
        reminders: <Reminder>[
          for (var i = 0; i < 5; i++) reminder('r$i', 13 + i, <int>[4]),
        ],
        now: now,
        clock: riyadh,
        horizonDays: 2,
      );
      expect(plan, hasLength(3));
      expect(plan.map((p) => p.reminderId), <String>['r0', 'r1', 'r2']);
    });

    test('keeps the soonest 56 with deterministic ids', () {
      final reminders = <Reminder>[
        reminder('a', 7, <int>[1, 2, 3, 4, 5, 6, 7]),
        reminder('b', 13, <int>[1, 2, 3, 4, 5, 6, 7]),
        reminder('c', 20, <int>[1, 2, 3, 4, 5, 6, 7]),
      ];
      final plan = planOccurrences(
        reminders: reminders,
        now: now,
        clock: riyadh,
      );
      expect(plan, hasLength(planCap));
      for (var i = 1; i < plan.length; i++) {
        expect(plan[i].at.isAfter(plan[i - 1].at), isTrue);
      }
      expect(plan.map((p) => p.id), <int>[
        for (var i = 0; i < planCap; i++) firstReminderNotificationId + i,
      ]);
      // Today's 07:00 is past; 13:00 and 20:00 today come first.
      expect(plan.first.reminderId, 'b');
      expect(
        planOccurrences(reminders: reminders, now: now, clock: riyadh),
        plan,
      );
      expect(plan.every((p) => isAzmReminderNotificationId(p.id)), isTrue);
    });

    test('two reminders every day fill exactly 56', () {
      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('a', 6, <int>[1, 2, 3, 4, 5, 6, 7]),
          reminder('b', 7, <int>[1, 2, 3, 4, 5, 6, 7]),
        ],
        now: DateTime.utc(2026, 10, 21, 0), // 03:00 Riyadh
        clock: riyadh,
      );
      expect(plan, hasLength(56));
    });
  });

  group('DST', () {
    test('Berlin spring forward: 18:00 stays 18:00; 02:30 moves to 03:00', () {
      final berlin = TzWallClock('Europe/Berlin');
      // Sunday 2026-03-29 is the spring-forward day (02:00 -> 03:00).
      final before = DateTime.utc(2026, 3, 27, 12);
      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 18, <int>[1, 2, 3, 4, 5, 6, 7]),
        ],
        now: before,
        clock: berlin,
        horizonDays: 5,
      );
      for (final item in plan) {
        expect(berlin.wallClockOf(item.at).minuteOfDay, 18 * 60);
      }
      expect(plan[1].at, DateTime.utc(2026, 3, 28, 17)); // CET, UTC+1
      expect(plan[2].at, DateTime.utc(2026, 3, 29, 16)); // CEST, UTC+2

      final gap = resolveWallClock(
        berlin,
        const LocalDate(2026, 3, 29),
        2 * 60 + 30,
      );
      expect(gap, DateTime.utc(2026, 3, 29, 1)); // 03:00 CEST
      expect(berlin.wallClockOf(gap!).minuteOfDay, 3 * 60);
    });

    test('New York fall back: an ambiguous 01:30 takes the first', () {
      final newYork = TzWallClock('America/New_York');
      // Sunday 2026-11-01: 02:00 EDT -> 01:00 EST, so 01:30 happens twice.
      final first = resolveWallClock(newYork, const LocalDate(2026, 11, 1), 90);
      expect(first, DateTime.utc(2026, 11, 1, 5, 30)); // 01:30 EDT (UTC-4)

      final plan = planOccurrences(
        reminders: <Reminder>[
          reminder('r1', 18, <int>[6, 7, 1]),
        ],
        now: DateTime.utc(2026, 10, 30, 12),
        clock: newYork,
        horizonDays: 4,
      );
      expect(plan.map((p) => p.at), <DateTime>[
        DateTime.utc(2026, 10, 31, 22), // Sat 18:00 EDT
        DateTime.utc(2026, 11, 1, 23), // Sun 18:00 EST
        DateTime.utc(2026, 11, 2, 23), // Mon 18:00 EST
      ]);
    });
  });

  group('snoozeInstant', () {
    test('30 minutes ahead in the day', () {
      final at = snoozeInstant(DateTime.utc(2026, 10, 21, 15), riyadh);
      expect(at, DateTime.utc(2026, 10, 21, 15, 30));
    });

    test('dropped between 23:00 and 05:00 local', () {
      // 22:40 Riyadh + 30 = 23:10.
      expect(snoozeInstant(DateTime.utc(2026, 10, 21, 19, 40), riyadh), isNull);
      // 04:20 + 30 = 04:50.
      expect(snoozeInstant(DateTime.utc(2026, 10, 21, 1, 20), riyadh), isNull);
      // 04:30 + 30 = 05:00 is allowed.
      expect(
        snoozeInstant(DateTime.utc(2026, 10, 21, 1, 30), riyadh),
        isNotNull,
      );
    });
  });

  group('defaultWeekdays', () {
    test('three days from Saturday is Saturday, Monday, Wednesday', () {
      expect(defaultWeekdays(3, 6), <int>[1, 3, 6]);
    });

    test('unknown falls back to three; seven is every day', () {
      expect(defaultWeekdays(null, 7), <int>[2, 4, 7]);
      expect(defaultWeekdays(9, 7), <int>[2, 4, 7]);
      expect(defaultWeekdays(7, 6), <int>[1, 2, 3, 4, 5, 6, 7]);
      expect(defaultWeekdays(1, 6), <int>[6]);
    });
  });

  group('caps and the offer rule', () {
    test('a document over five reminders or three per day is refused', () {
      final five = ReminderDocument(
        reminders: <Reminder>[
          for (var i = 0; i < 5; i++) reminder('r$i', 6 + i, <int>[i + 1]),
        ],
      );
      expect(
        () => five.upsert(reminder('r9', 20, <int>[7])),
        throwsA(
          isA<ReminderLimitException>().having(
            (e) => e.kind,
            'kind',
            ReminderLimit.tooManyReminders,
          ),
        ),
      );
      final three = ReminderDocument(
        reminders: <Reminder>[
          for (var i = 0; i < 3; i++) reminder('r$i', 6 + i, <int>[2]),
        ],
      );
      expect(
        () => three.upsert(reminder('r9', 20, <int>[2, 3])),
        throwsA(
          isA<ReminderLimitException>().having((e) => e.weekday, 'day', 2),
        ),
      );
      // A disabled fourth reminder on that day is allowed.
      expect(
        three.upsert(reminder('r9', 20, <int>[2], enabled: false)).reminders,
        hasLength(4),
      );
    });

    test('SR6-D02: the offer waits for the second completed workout', () {
      expect(shouldOfferReminder(ReminderDocument()), isFalse);
      expect(
        shouldOfferReminder(ReminderDocument(completedWorkouts: 1)),
        isFalse,
      );
      expect(
        shouldOfferReminder(ReminderDocument(completedWorkouts: 2)),
        isTrue,
      );
      expect(
        shouldOfferReminder(
          ReminderDocument(completedWorkouts: 3, offerShown: true),
        ),
        isFalse,
      );
    });
  });
}
