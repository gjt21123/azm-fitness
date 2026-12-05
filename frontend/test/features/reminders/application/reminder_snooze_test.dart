import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/reminders/application/reminder_offer_controller.dart';
import 'package:azm_app/features/reminders/application/reminder_snooze.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_test_support.dart';

/// SR6b: RFC-0002 criterion 9 (the 30-minute snooze, its rules and how
/// reconcile treats it) and the offer gate's store rules (criterion 5).
void main() {
  const text = ReminderNotificationText(
    title: 'Your workout time',
    body: 'Body',
    channelName: 'Workout reminders',
    channelDescription: 'Description',
    snoozeAction: 'Remind me in 30 min',
  );

  late FakeReminderScheduler scheduler;

  setUp(() {
    ensureTimeZones();
    scheduler = FakeReminderScheduler(enabled: true);
  });

  Future<PlannedNotification?> snooze({
    int? id = firstReminderNotificationId,
    String? action = reminderSnoozeActionId,
    DateTime? now,
  }) => snoozeReminder(
    notificationId: id,
    actionId: action,
    now: now ?? reminderTestNow,
    clock: TzWallClock('Asia/Riyadh'),
    scheduler: scheduler,
    text: text,
  );

  group('snoozeReminder', () {
    test('schedules one notification 30 minutes ahead, id 11000', () async {
      final planned = await snooze();
      expect(planned, isNotNull);
      expect(planned!.id, snoozeNotificationId);
      expect(planned.at, reminderTestNow.add(const Duration(minutes: 30)));
      final pending = scheduler.pending[snoozeNotificationId]!;
      expect(pending.planned, planned);
      expect(pending.text.title, text.title);
      expect(pending.text.body, text.body);
      expect(
        pending.text.snoozeAction,
        isNull,
        reason: 'one snooze per occurrence: the snooze has no action',
      );
    });

    test('a second snooze replaces the first, never adds one', () async {
      await snooze(id: firstReminderNotificationId);
      await snooze(id: firstReminderNotificationId + 1);
      expect(scheduler.pending.keys, <int>[snoozeNotificationId]);
    });

    test('refuses the snooze itself, a foreign id, a tap and unknown '
        'actions', () async {
      expect(await snooze(id: snoozeNotificationId), isNull);
      expect(await snooze(id: 42), isNull);
      expect(await snooze(id: lastReminderNotificationId + 2), isNull);
      expect(await snooze(id: null), isNull);
      expect(await snooze(action: null), isNull, reason: 'a plain tap');
      expect(await snooze(action: 'azm.reminder.snooze/../x'), isNull);
      expect(scheduler.pending, isEmpty);
    });

    test('drops a snooze landing between 23:00 and 05:00 local', () async {
      // 22:45 Riyadh (UTC+3) → 23:15: dropped.
      expect(await snooze(now: DateTime.utc(2026, 10, 21, 19, 45)), isNull);
      // 04:20 → 04:50: dropped.
      expect(await snooze(now: DateTime.utc(2026, 10, 21, 1, 20)), isNull);
      expect(scheduler.pending, isEmpty);
      // 04:35 → 05:05: allowed. 22:29 → 22:59: allowed.
      expect(await snooze(now: DateTime.utc(2026, 10, 21, 1, 35)), isNotNull);
      expect(await snooze(now: DateTime.utc(2026, 10, 21, 19, 29)), isNotNull);
    });
  });

  group('reconcile and the snooze', () {
    late InMemoryReminderStore store;
    late ProviderContainer container;

    setUp(() {
      store = InMemoryReminderStore(
        storedReminders(<Reminder>[
          Reminder(id: 'r1', minuteOfDay: 18 * 60, weekdays: <int>[3, 4]),
        ]),
      );
      container = ProviderContainer(
        overrides: reminderOverrides(store: store, scheduler: scheduler),
      );
      addTearDown(container.dispose);
    });

    RemindersController controller() =>
        container.read(remindersControllerProvider.notifier);

    test('occurrences carry the localized snooze action', () async {
      container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.arabic);
      await controller().start();
      final first = scheduler.pending[firstReminderNotificationId]!;
      expect(first.text.snoozeAction, 'ذكّرني بعد 30 دقيقة');
    });

    test('a pending snooze survives a re-plan while reminders are on, and '
        'goes when they are all off', () async {
      await controller().start();
      await snooze();
      await controller().reconcile();
      await controller().refreshPermission();
      expect(scheduler.pending.containsKey(snoozeNotificationId), isTrue);

      await controller().setEnabled('r1', false);
      expect(scheduler.pending, isEmpty);
    });

    test('permission revoked removes the snooze with the plan', () async {
      await controller().start();
      await snooze();
      scheduler.enabled = false;
      await controller().refreshPermission();
      expect(scheduler.pending, isEmpty);
    });

    test('sign-out clears the snooze too', () async {
      await controller().start();
      await snooze();
      await controller().clearAll();
      expect(scheduler.pending, isEmpty);
    });
  });

  group('ReminderOfferController (unit)', () {
    late InMemoryReminderStore store;
    late ProviderContainer container;

    setUp(() {
      store = InMemoryReminderStore();
      container = ProviderContainer(
        overrides: reminderOverrides(store: store, scheduler: scheduler),
      );
      addTearDown(container.dispose);
    });

    ReminderOfferController gate() =>
        container.read(reminderOfferControllerProvider.notifier);

    test('counts each session once and claims from the second', () async {
      expect(await gate().claimsSummary('s1'), isFalse);
      expect(await gate().claimsSummary('s1'), isFalse, reason: 'decided');
      expect(await gate().claimsSummary('s2'), isTrue);
      expect(container.read(reminderOfferControllerProvider), 's2');
      expect(await gate().claimsSummary('s2'), isTrue, reason: 'still s2');
      expect(decodeReminderDocument(store.raw).document.offerShown, isTrue);
      gate().dismiss();
      expect(container.read(reminderOfferControllerProvider), isNull);
      expect(await gate().claimsSummary('s3'), isFalse, reason: 'once');
    });

    test('markOfferShown reports a store failure', () async {
      final reminders = container.read(remindersControllerProvider.notifier);
      await reminders.start();
      expect(await reminders.markOfferShown(), isTrue);
      store.failure = StateError('disk full');
      expect(await reminders.markOfferShown(), isFalse);
    });

    test('a failed reminder load fails closed', () async {
      store.failure = StateError('no store');
      expect(await gate().claimsSummary('s1'), isFalse);
      expect(await gate().claimsSummary('s2'), isFalse);
      expect(container.read(reminderOfferControllerProvider), isNull);
    });
  });
}
