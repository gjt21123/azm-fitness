import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/features/reminders/application/first_weekday.dart';
import 'package:azm_app/features/reminders/application/reminder_snooze.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/reminders/presentation/reminder_screens.dart';
import 'package:azm_app/features/workout/presentation/next_workout_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/reminder_app_harness.dart';
import '../../support/reminder_test_support.dart';

/// PF5 (D-056) and the folded REA4 row RM2 (TECHNICAL-1.8.2 C34–C36): the
/// reminders page title and clock, the time dial from the card, the
/// user's first day of the week, the 10-minute "Later" action and the
/// next-workout sheet's seven-day reminder.
void main() {
  const text = ReminderNotificationText(
    title: 'Your workout time',
    body: 'Body',
    channelName: 'Workout reminders',
    channelDescription: 'Description',
    snoozeAction: 'Remind me in 30 min',
    laterAction: 'Later',
  );

  Reminder reminder(String id, int hour, List<int> days) =>
      Reminder(id: id, minuteOfDay: hour * 60, weekdays: days);

  group('RM2 "Later" (C35)', () {
    late FakeReminderScheduler scheduler;

    setUp(() {
      ensureTimeZones();
      scheduler = FakeReminderScheduler(enabled: true);
    });

    Future<PlannedNotification?> act(String action, {DateTime? now}) =>
        snoozeReminder(
          notificationId: firstReminderNotificationId,
          actionId: action,
          now: now ?? reminderTestNow,
          clock: TzWallClock('Asia/Riyadh'),
          scheduler: scheduler,
          text: text,
        );

    test('"Later" schedules the snooze slot 10 minutes ahead', () async {
      final planned = await act(reminderLaterActionId);
      expect(planned, isNotNull);
      expect(planned!.id, snoozeNotificationId);
      expect(planned.at, reminderTestNow.add(const Duration(minutes: 10)));
      final pending = scheduler.pending[snoozeNotificationId]!;
      expect(pending.text.laterAction, isNull, reason: 'one snooze only');
      expect(pending.text.snoozeAction, isNull);
    });

    test('the 30-minute snooze is unchanged', () async {
      final planned = await act(reminderSnoozeActionId);
      expect(planned!.at, reminderTestNow.add(const Duration(minutes: 30)));
    });

    test('"Later" keeps the 23:00–05:00 guard', () async {
      // 22:55 in Riyadh (UTC+3): ten minutes later is 23:05.
      final late = DateTime.utc(2026, 10, 21, 19, 55);
      expect(await act(reminderLaterActionId, now: late), isNull);
      // 22:45: 22:55 still rings.
      final before = DateTime.utc(2026, 10, 21, 19, 45);
      expect(await act(reminderLaterActionId, now: before), isNotNull);
    });

    test('an unknown action does nothing', () async {
      expect(await act('azm.reminder.other'), isNull);
      expect(scheduler.pending, isEmpty);
    });

    test('the notification text carries both labels in each language', () {
      final en = reminderNotificationTextFor(const Locale('en'));
      expect(en.laterAction, 'Later');
      expect(en.snoozeAction, isNotNull);
      final ar = reminderNotificationTextFor(const Locale('ar'));
      expect(ar.laterAction, 'لاحقًا');
    });
  });

  group('RM2 next-workout reminder (C34)', () {
    test('a new reminder rings on all seven days', () {
      final made = nextWorkoutReminder(
        const <Reminder>[],
        21 * 60,
        newId: () => 'r9',
      );
      expect(made.id, 'r9');
      expect(made.minuteOfDay, 21 * 60);
      expect(made.weekdays.toSet(), <int>{1, 2, 3, 4, 5, 6, 7});
      expect(made.enabled, isTrue);
    });

    test('an every-day reminder at that time is reused, switched on', () {
      final existing = reminder('r1', 21, <int>[
        1,
        2,
        3,
        4,
        5,
        6,
        7,
      ]).copyWith(enabled: false);
      final made = nextWorkoutReminder(
        <Reminder>[
          reminder('r0', 21, <int>[3]),
          existing,
        ],
        21 * 60,
        newId: () => fail('no new id for a duplicate'),
      );
      expect(made.id, 'r1');
      expect(made.enabled, isTrue);
    });
  });

  group('PF5 first day of the week (Q12)', () {
    test('weekdaysFrom starts at the given ISO day', () {
      expect(weekdaysFrom(DateTime.sunday), <int>[7, 1, 2, 3, 4, 5, 6]);
      expect(weekdaysFrom(DateTime.saturday), <int>[6, 7, 1, 2, 3, 4, 5]);
    });

    test('with no profile the week starts on Sunday', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(userFirstWeekdayProvider), DateTime.sunday);
    });
  });

  group('PF5 reminders page', () {
    testWidgets('title "Set reminder"; the time on the card opens the '
        'dial and saves the new time on the same reminder (p123/p124)', (
      tester,
    ) async {
      final h = ReminderAppHarness(
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 18, <int>[3, 5]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.text('Set reminder'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reminder-time-r1')));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      expect(find.text('Edit reminder'), findsNothing);
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '7');
      await tester.enterText(find.byType(TextField).at(1), '30');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('7:30 PM'), findsOneWidget);
      final saved = h.container.read(remindersControllerProvider).reminders;
      expect(saved, hasLength(1));
      expect(saved.single.id, 'r1');
      expect(saved.single.minuteOfDay, 19 * 60 + 30);
      expect(saved.single.weekdays.toSet(), <int>{3, 5});
    });

    testWidgets('Arabic reads a 24-hour clock and the weekdays from Sunday', (
      tester,
    ) async {
      final h = ReminderAppHarness(
        locale: const Locale('ar'),
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 21, <int>[6, 7]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.text('ضبط التذكير'), findsOneWidget);
      expect(find.text('21:00'), findsOneWidget);
      // Sunday before Saturday: the week starts on Sunday by default.
      final days = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((d) => d.contains('الأحد') || d.contains('أحد'));
      expect(days.indexOf('أحد'), lessThan(days.indexOf('سبت')));
    });

    testWidgets('the editor lists the weekdays from the profile first day', (
      tester,
    ) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(
        tester,
        location:
            '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderEditPath}',
      );
      final first = h.container.read(userFirstWeekdayProvider);
      final toggles = find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'reminder-weekday-',
            ),
      );
      final firstKey =
          (tester.widget<Semantics>(toggles.first).key! as ValueKey<String>)
              .value;
      expect(firstKey, 'reminder-weekday-$first');
    });
  });
}
