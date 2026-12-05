import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_test_support.dart';

void main() {
  late InMemoryReminderStore store;
  late FakeReminderScheduler scheduler;
  late ProviderContainer container;
  late DateTime now;

  ProviderContainer build() {
    final created = ProviderContainer(
      overrides: reminderOverrides(
        store: store,
        scheduler: scheduler,
        now: () => now,
      ),
    );
    addTearDown(created.dispose);
    return created;
  }

  RemindersController controller() =>
      container.read(remindersControllerProvider.notifier);
  RemindersState state() => container.read(remindersControllerProvider);

  Reminder daily(String id, int hour) => Reminder(
    id: id,
    minuteOfDay: hour * 60,
    weekdays: <int>[1, 2, 3, 4, 5, 6, 7],
  );

  setUp(() {
    now = reminderTestNow;
    store = InMemoryReminderStore();
    scheduler = FakeReminderScheduler(enabled: true);
    container = build();
  });

  test('start reads the store and arms the plan', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    await controller().start();
    expect(state().status, RemindersStatus.ready);
    expect(state().permission, ReminderPermission.granted);
    expect(scheduler.pending, hasLength(28));
    expect(state().plan, hasLength(28));
    final first = scheduler.pending[firstReminderNotificationId]!;
    expect(first.planned.at, DateTime.utc(2026, 10, 21, 15));
    expect(first.text.title, isNotEmpty);
  });

  test('reconcile is idempotent and leaves foreign ids alone', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    scheduler.addForeign(42, DateTime.utc(2027));
    await controller().start();
    final first = Map.of(scheduler.pending);
    await controller().reconcile();
    await controller().reconcile();
    expect(scheduler.pending.keys.toSet(), first.keys.toSet());
    for (final id in first.keys) {
      expect(scheduler.pending[id]!.planned, first[id]!.planned);
    }
    expect(scheduler.pending.containsKey(42), isTrue);
  });

  test('a store failure is a failed load; retry recovers', () async {
    store.failure = Exception('io');
    await controller().start();
    expect(state().status, RemindersStatus.failed);
    expect(scheduler.scheduleCount, 0);
    store.failure = null;
    await controller().load();
    expect(state().status, RemindersStatus.ready);
  });

  test('a corrupt document schedules nothing and is not overwritten', () async {
    store.raw = '{broken';
    scheduler.pending[firstReminderNotificationId + 3] = (
      planned: PlannedNotification(
        id: firstReminderNotificationId + 3,
        reminderId: 'old',
        at: DateTime.utc(2026, 10, 30),
      ),
      text: const ReminderNotificationText(
        title: '',
        body: '',
        channelName: '',
        channelDescription: '',
      ),
    );
    await controller().start();
    expect(state().unreadable, isTrue);
    expect(scheduler.pending, isEmpty);
    await controller().recordCompletion('s1');
    expect(store.raw, '{broken');
    // The user acts: the document is replaced.
    await controller().save(daily('r1', 18));
    expect(state().unreadable, isFalse);
    expect(store.raw, isNot('{broken'));
  });

  test('edits reconcile: add, disable, delete', () async {
    await controller().start();
    expect(scheduler.pending, isEmpty);
    await controller().save(daily('r1', 18));
    expect(scheduler.pending, hasLength(28));
    await controller().setEnabled('r1', false);
    expect(scheduler.pending, isEmpty);
    await controller().setEnabled('r1', true);
    expect(scheduler.pending, hasLength(28));
    await controller().delete('r1');
    expect(scheduler.pending, isEmpty);
    expect(state().reminders, isEmpty);
  });

  test(
    'max five reminders and three per day are enforced before writing',
    () async {
      await controller().start();
      for (var i = 0; i < 5; i++) {
        await controller().save(
          Reminder(id: 'r$i', minuteOfDay: 360 + i, weekdays: <int>[i + 1]),
        );
      }
      final writes = store.writeCount;
      expect(
        () => controller().save(
          Reminder(id: 'r9', minuteOfDay: 600, weekdays: <int>[7]),
        ),
        throwsA(isA<ReminderLimitException>()),
      );
      expect(store.writeCount, writes);
      expect(state().reminders, hasLength(5));
    },
  );

  test('a scheduler failure keeps the settings and reports it', () async {
    await controller().start();
    scheduler.failure = Exception('plugin');
    await controller().save(daily('r1', 18));
    expect(state().scheduleFailed, isTrue);
    expect(state().reminders, hasLength(1));
    scheduler.failure = null;
    await controller().reconcile();
    expect(state().scheduleFailed, isFalse);
    expect(scheduler.pending, hasLength(28));
  });

  group('permission', () {
    test('not asked, then denied after the OS prompt', () async {
      scheduler
        ..enabled = false
        ..grantOnRequest = false;
      store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
      await controller().start();
      expect(state().permission, ReminderPermission.notDetermined);
      expect(scheduler.pending, isEmpty);
      expect(state().silenced, isTrue);
      final result = await controller().requestPermission();
      expect(result, ReminderPermission.denied);
      expect(scheduler.requestCount, 1);
      expect(
        ReminderDocument.fromJson(
          decodeReminderDocument(store.raw).document.toJson(),
        ).permissionAsked,
        isTrue,
      );
    });

    test('granted on request arms the plan', () async {
      scheduler.enabled = false;
      store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
      await controller().start();
      expect(
        await controller().requestPermission(),
        ReminderPermission.granted,
      );
      expect(scheduler.pending, hasLength(28));
    });

    test('an OS failure throws and saves nothing', () async {
      scheduler
        ..enabled = false
        ..requestFailure = Exception('os');
      await controller().start();
      await expectLater(controller().requestPermission(), throwsException);
      expect(store.raw, isNull);
    });

    test('revoked later: resume cancels, re-grant re-arms', () async {
      store.raw = storedReminders(<Reminder>[
        daily('r1', 18),
      ], permissionAsked: true);
      await controller().start();
      expect(scheduler.pending, hasLength(28));
      scheduler.enabled = false;
      await controller().refreshPermission();
      expect(state().permission, ReminderPermission.denied);
      expect(scheduler.pending, isEmpty);
      expect(state().reminders, hasLength(1));
      scheduler.enabled = true;
      await controller().refreshPermission();
      expect(scheduler.pending, hasLength(28));
    });
  });

  test('a completed workout drops today and counts once per session', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    await controller().start();
    expect(state().plan.first.at, DateTime.utc(2026, 10, 21, 15));
    await controller().recordCompletion('s1');
    await controller().recordCompletion('s1');
    expect(state().document.lastTrainedOn, const LocalDate(2026, 10, 21));
    expect(state().document.completedWorkouts, 1);
    expect(state().plan.first.at, DateTime.utc(2026, 10, 22, 15));
    expect(scheduler.pending, hasLength(27));
    await controller().recordCompletion('s2');
    expect(state().document.completedWorkouts, 2);
    expect(shouldOfferReminder(state().document), isTrue);
    await controller().markOfferShown();
    expect(shouldOfferReminder(state().document), isFalse);
  });

  test('a language change re-schedules in the chosen language', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await controller().start();
    expect(
      scheduler.pending[firstReminderNotificationId]!.text.title,
      'Your workout time',
    );
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await controller().reconcile();
    expect(
      scheduler.pending[firstReminderNotificationId]!.text.title,
      'موعد تمرينك',
    );
    expect(
      scheduler.pending[firstReminderNotificationId]!.text.channelName,
      'تذكيرات التمرين',
    );
  });

  test('the notification text carries no personal data (TM-30)', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    await controller().start();
    final text = scheduler.pending.values.first.text;
    for (final value in <String>[text.title, text.body]) {
      expect(value, isNot(contains('{')));
      expect(value, isNot(contains('r1')));
    }
  });

  test('clearAll cancels every AZM id and deletes the key', () async {
    store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
    scheduler.addForeign(42, DateTime.utc(2027));
    await controller().start();
    await controller().clearAll();
    expect(store.raw, isNull);
    expect(scheduler.pending.keys, <int>[42]);
    expect(state().reminders, isEmpty);
  });

  test(
    'the 28-day window ends: after a month away nothing old fires',
    () async {
      store.raw = storedReminders(<Reminder>[daily('r1', 18)]);
      await controller().start();
      final last = state().plan.last.at;
      expect(
        last.isBefore(reminderTestNow.add(const Duration(days: 28))),
        isTrue,
      );
    },
  );

  test('the tap payload is an opaque constant (TM-29)', () {
    expect(isReminderTapPayload(reminderTapPayload), isTrue);
    expect(isReminderTapPayload('/home'), isFalse);
    expect(isReminderTapPayload('azm.reminder?route=/profile'), isFalse);
    expect(isReminderTapPayload(null), isFalse);
  });
}
