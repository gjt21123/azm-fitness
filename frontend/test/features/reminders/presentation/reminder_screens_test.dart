import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_app_harness.dart';
import '../../../support/reminder_test_support.dart';
import '../../../support/semantics_actions.dart';

/// SR6/RFC-0002 §8: every state of SET-04 (list and editor), ONB-13 (the
/// pre-permission explanation) and STATE-04 (denied/revoked), against the
/// real controller with a fake scheduler and an in-memory store.
/// QA2-F19: a selected weekday is its name plus the `selected` flag; the
/// label no longer repeats "selected".
Finder daySelected(String day) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == day &&
      (widget.properties.selected ?? false),
);

void main() {
  Reminder reminder(String id, int hour, List<int> days) =>
      Reminder(id: id, minuteOfDay: hour * 60, weekdays: days);

  const explainPath =
      '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderExplainPath}';
  const editPath =
      '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderEditPath}';

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 10 && finder.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  group('SET-04 list', () {
    testWidgets('loading shows the skeleton, then the empty state', (
      tester,
    ) async {
      final store = PendingReminderStore();
      final h = ReminderAppHarness(store: store);
      addTearDown(h.dispose);
      await h.pump(tester, settle: false);
      expect(find.byKey(const Key('reminders-loading')), findsOneWidget);
      store.release();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
      expect(find.text('No reminders yet'), findsOneWidget);
    });

    testWidgets('a broken device store shows the error and retries', (
      tester,
    ) async {
      final store = InMemoryReminderStore()..failure = Exception('io');
      final h = ReminderAppHarness(store: store);
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.byKey(const Key('reminders-error')), findsOneWidget);
      store.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
    });

    testWidgets('rows show time, weekdays, next occurrence and a switch', (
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
      expect(find.text('6:00 PM'), findsOneWidget);
      expect(find.text('Wed, Fri'), findsOneWidget);
      expect(find.text('Next: Wed, Oct 21 6:00 PM'), findsOneWidget);
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('reminder-switch-r1')))
            .value,
        isTrue,
      );
      expect(
        find.bySemanticsLabel('Reminder at 6:00 PM, Wed, Fri'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('reminder-switch-r1')));
      await tester.pumpAndSettle();
      expect(h.scheduler.pending, isEmpty);
      expect(find.textContaining('Next:'), findsNothing);

      await tester.tap(find.byKey(const Key('reminder-delete-r1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
    });

    testWidgets('a scheduler failure marks the row and retries', (
      tester,
    ) async {
      final scheduler = FakeReminderScheduler(enabled: true)
        ..failure = Exception('plugin');
      final h = ReminderAppHarness(
        scheduler: scheduler,
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 18, <int>[3]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(
        find.byKey(const Key('reminder-not-scheduled-r1')),
        findsOneWidget,
      );
      scheduler.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminder-not-scheduled-r1')), findsNothing);
      expect(scheduler.pending, hasLength(4));
    });

    testWidgets('five reminders disable the "+" and say why', (tester) async {
      final h = ReminderAppHarness(
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            for (var i = 0; i < 5; i++) reminder('r$i', 6 + i, <int>[i + 1]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      await scrollTo(tester, find.byKey(const Key('reminders-limit')));
      // RP5b (p123): the floating "+" turns grey and does nothing.
      final button = tester.widget<FloatingActionButton>(
        find.byKey(const Key('reminders-add')),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('a corrupt document is reported and nothing is scheduled', (
      tester,
    ) async {
      final h = ReminderAppHarness(store: InMemoryReminderStore('{broken'));
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.byKey(const Key('reminders-unreadable')), findsOneWidget);
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
      expect(h.store.raw, '{broken');
    });
  });

  group('permission flow', () {
    testWidgets('not asked: the primer opens over the list (p122) without '
        'asking; "Maybe later" closes it', (tester) async {
      final scheduler = FakeReminderScheduler();
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Turn on notifications'), findsOneWidget);
      expect(find.byKey(const Key('reminder-explain-preview')), findsOneWidget);
      expect(scheduler.requestCount, 0, reason: 'never prompted unasked');

      await tester.tap(find.byKey(const Key('reminder-explain-not-now')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
      expect(scheduler.requestCount, 0);
    });

    testWidgets('not asked: "+" opens the primer, then the OS prompt, then '
        'the editor', (tester) async {
      final scheduler = FakeReminderScheduler();
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester);
      await tester.tap(find.byKey(const Key('reminder-explain-close')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);

      await tester.tap(find.byKey(const Key('reminders-add')));
      await tester.pumpAndSettle();
      expect(find.text('Turn on notifications'), findsOneWidget);
      expect(scheduler.requestCount, 0);
      await tester.tap(find.byKey(const Key('reminder-explain-enable')));
      await tester.pumpAndSettle();
      expect(scheduler.requestCount, 1);
      expect(find.text('New reminder'), findsOneWidget);
    });

    testWidgets('a refusal in the primer sheet shows STATE-04 there and on '
        'the list', (tester) async {
      final scheduler = FakeReminderScheduler(grantOnRequest: false);
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester);
      await tester.tap(find.byKey(const Key('reminder-explain-enable')));
      await tester.pumpAndSettle();
      expect(scheduler.requestCount, 1);
      expect(find.byKey(const Key('reminders-denied')), findsWidgets);
      await tester.ensureVisible(
        find.byKey(const Key('reminder-explain-not-now')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reminder-explain-not-now')));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(const Key('reminders-denied')), findsOneWidget);
    });

    testWidgets('allowed already: no primer on the list', (tester) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(const Key('reminders-add')), findsOneWidget);
    });

    testWidgets('already allowed (Android 12 and lower): no OS dialog', (
      tester,
    ) async {
      final scheduler = FakeReminderScheduler(enabled: true);
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester, location: explainPath);
      await tester.tap(find.byKey(const Key('reminder-explain-enable')));
      await tester.pumpAndSettle();
      expect(scheduler.requestCount, 0);
      expect(find.text('New reminder'), findsOneWidget);
    });

    testWidgets('denied at the prompt shows STATE-04 with a settings link', (
      tester,
    ) async {
      final scheduler = FakeReminderScheduler(grantOnRequest: false);
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester, location: explainPath);
      await tester.tap(find.byKey(const Key('reminder-explain-enable')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-denied')), findsOneWidget);
      await scrollTo(tester, find.byKey(const Key('reminders-denied-action')));
      await tester.tap(find.byKey(const Key('reminders-denied-action')));
      await tester.pumpAndSettle();
      expect(scheduler.openSettingsCount, 1);
    });

    testWidgets('an OS failure shows the error and saves nothing', (
      tester,
    ) async {
      final scheduler = FakeReminderScheduler()
        ..requestFailure = Exception('os');
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester, location: explainPath);
      await tester.tap(find.byKey(const Key('reminder-explain-enable')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminder-explain-error')), findsOneWidget);
      expect(h.store.raw, isNull);
      scheduler.requestFailure = null;
      await scrollTo(tester, find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('New reminder'), findsOneWidget);
    });

    testWidgets('"Not now" returns to the list without asking', (tester) async {
      final scheduler = FakeReminderScheduler();
      final h = ReminderAppHarness(scheduler: scheduler);
      addTearDown(h.dispose);
      await h.pump(tester, location: explainPath);
      await scrollTo(tester, find.byKey(const Key('reminder-explain-not-now')));
      await tester.tap(find.byKey(const Key('reminder-explain-not-now')));
      await tester.pumpAndSettle();
      expect(scheduler.requestCount, 0);
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
    });

    testWidgets('revoked later: the panel and the Settings badge appear; '
        'reminders are kept and re-armed on return', (tester) async {
      final scheduler = FakeReminderScheduler(enabled: true);
      final h = ReminderAppHarness(
        scheduler: scheduler,
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 18, <int>[3]),
          ], permissionAsked: true),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.byKey(const Key('reminders-denied')), findsNothing);
      scheduler.enabled = false;
      await h.container
          .read(remindersControllerProvider.notifier)
          .refreshPermission();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-denied')), findsOneWidget);
      expect(find.byKey(const Key('reminder-row-r1')), findsOneWidget);
      expect(scheduler.pending, isEmpty);

      h.container.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      // RP5: the row lives in Settings → General Settings (d086b).
      await scrollTo(tester, find.byKey(const Key('settings-general')));
      await tester.tap(find.byKey(const Key('settings-general')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('settings-reminders')));
      expect(find.text('Notifications off'), findsOneWidget);

      scheduler.enabled = true;
      await h.container
          .read(remindersControllerProvider.notifier)
          .refreshPermission();
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);
      expect(scheduler.pending, hasLength(4));
    });
  });

  group('SET-04 editor', () {
    testWidgets('defaults: 18:00 on three days from the user first day', (
      tester,
    ) async {
      final h = ReminderAppHarness(locale: const Locale('ar'));
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      // PF5 (Q12): with no first day chosen the week starts on Sunday, in
      // Arabic too: Sunday, Tuesday, Thursday.
      for (final day in <String>['الأحد', 'الثلاثاء', 'الخميس']) {
        expect(daySelected(day), findsOneWidget, reason: day);
      }
      expect(
        find.bySemanticsLabel(RegExp('^السبت، غير محدد\$')),
        findsOneWidget,
      );
      await scrollTo(tester, find.byKey(const Key('reminder-editor-save')));
      await tester.tap(find.byKey(const Key('reminder-editor-save')));
      await tester.pumpAndSettle();
      final saved = decodeReminderDocument(h.store.raw).document.reminders;
      expect(saved.single.minuteOfDay, 18 * 60);
      expect(saved.single.weekdays, <int>[2, 4, 7]);
      expect(find.byKey(const Key('reminder-row-r1')), findsOneWidget);
    });

    testWidgets('weekday toggles carry 48 dp targets and change selection', (
      tester,
    ) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      final size = tester.getSize(find.byKey(const Key('reminder-weekday-7')));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(daySelected('Sunday'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reminder-weekday-7')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Sunday, not selected'), findsOneWidget);
    });

    testWidgets('QA2-F01: a screen reader can toggle a day and open the '
        'time picker', (tester) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      expect(daySelected('Sunday'), findsOneWidget);

      await semanticsTap(tester, find.byKey(const Key('reminder-weekday-7')));
      expect(find.bySemanticsLabel('Sunday, not selected'), findsOneWidget);

      await semanticsTap(tester, find.byKey(const Key('reminder-editor-time')));
      expect(find.byType(TimePickerDialog), findsOneWidget);
    });

    testWidgets('QA2-F05: a broken device store shows the error, not an '
        'endless skeleton, and retries', (tester) async {
      final store = InMemoryReminderStore()..failure = Exception('io');
      final h = ReminderAppHarness(store: store);
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      expect(find.byKey(const Key('reminder-editor-loading')), findsNothing);
      expect(find.byKey(const Key('reminder-editor-error')), findsOneWidget);

      store.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminder-editor-error')), findsNothing);
      expect(daySelected('Sunday'), findsOneWidget);
    });

    testWidgets('no day selected is refused', (tester) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      for (final day in <int>[7, 2, 4]) {
        await tester.tap(find.byKey(Key('reminder-weekday-$day')));
        await tester.pump();
      }
      await scrollTo(tester, find.byKey(const Key('reminder-editor-save')));
      await tester.tap(find.byKey(const Key('reminder-editor-save')));
      await tester.pumpAndSettle();
      expect(find.text('Choose at least one day.'), findsOneWidget);
      expect(h.store.raw, isNull);
    });

    testWidgets('a fourth reminder on one day is refused by name', (
      tester,
    ) async {
      final h = ReminderAppHarness(
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            for (var i = 0; i < 3; i++) reminder('r$i', 6 + i, <int>[7]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      await scrollTo(tester, find.byKey(const Key('reminder-editor-save')));
      await tester.tap(find.byKey(const Key('reminder-editor-save')));
      await tester.pumpAndSettle();
      expect(find.text('Sunday already has three reminders.'), findsOneWidget);
    });

    testWidgets('editing an existing reminder changes its time and deletes', (
      tester,
    ) async {
      final h = ReminderAppHarness(
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 18, <int>[3]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      // PF5: the time itself opens the dial; the rest of the card the editor.
      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      expect(find.text('Edit reminder'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reminder-editor-time')));
      await tester.pumpAndSettle();
      // The platform time picker: switch to text input and type 07:30 PM.
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '7');
      await tester.enterText(find.byType(TextField).at(1), '30');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('reminder-editor-save')));
      await tester.tap(find.byKey(const Key('reminder-editor-save')));
      await tester.pumpAndSettle();
      expect(find.text('7:30 PM'), findsOneWidget);

      await tester.tap(find.text('Repeat'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('reminder-editor-delete')));
      await tester.tap(find.byKey(const Key('reminder-editor-delete')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
    });
  });

  testWidgets('the Settings row opens the reminders list', (tester) async {
    final h = ReminderAppHarness();
    addTearDown(h.dispose);
    await h.pump(tester, location: AzmRoutes.profilePath);
    // RP5: the row lives in Settings → General Settings (d086b).
    await scrollTo(tester, find.byKey(const Key('settings-general')));
    await tester.tap(find.byKey(const Key('settings-general')));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('settings-reminders')));
    expect(find.text('Off'), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-reminders')));
    await tester.pumpAndSettle();
    // PF5 (p123): «ضبط التذكير» / "Set reminder".
    expect(find.text('Set reminder'), findsOneWidget);
    expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
  });

  group('UX2', () {
    testWidgets('QA2-F18: two rows at the same time read apart by their days', (
      tester,
    ) async {
      final h = ReminderAppHarness(
        store: InMemoryReminderStore(
          storedReminders(<Reminder>[
            reminder('r1', 18, <int>[3]),
            reminder('r2', 18, <int>[5]),
          ]),
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(find.bySemanticsLabel('Reminder at 6:00 PM, Wed'), findsOneWidget);
      expect(find.bySemanticsLabel('Reminder at 6:00 PM, Fri'), findsOneWidget);
      expect(
        find.byTooltip('Delete the reminder at 6:00 PM, Wed'),
        findsOneWidget,
      );
      expect(
        find.byTooltip('Delete the reminder at 6:00 PM, Fri'),
        findsOneWidget,
      );
      expect(find.byTooltip('Delete reminder'), findsNothing);
    });

    testWidgets('QA2-F19: a selected day says "selected" once', (tester) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      final node = tester.getSemantics(
        find.byKey(const Key('reminder-weekday-7')),
      );
      expect(node.label, 'Sunday');
      expect(node, isSemantics(isSelected: true, isButton: true));
      await tester.tap(find.byKey(const Key('reminder-weekday-7')));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byKey(const Key('reminder-weekday-7'))).label,
        'Sunday, not selected',
      );
    });

    testWidgets('QA2-F20/F26: a failed save shows the error as a live region', (
      tester,
    ) async {
      final store = InMemoryReminderStore();
      final h = ReminderAppHarness(store: store);
      addTearDown(h.dispose);
      await h.pump(tester, location: editPath);
      store.failure = Exception('io');
      await scrollTo(tester, find.byKey(const Key('reminder-editor-save')));
      await tester.tap(find.byKey(const Key('reminder-editor-save')));
      await tester.pumpAndSettle();
      final error = find.byKey(const Key('reminder-editor-error'));
      expect(error, findsOneWidget);
      expect(find.text("Couldn't save. Try again."), findsOneWidget);
      expect(tester.getSemantics(error), isSemantics(isLiveRegion: true));
      expect(store.raw, isNull);
    });

    testWidgets('QA2-F21: the explanation title is a heading', (tester) async {
      final h = ReminderAppHarness();
      addTearDown(h.dispose);
      await h.pump(tester, location: explainPath);
      expect(
        tester.getSemantics(find.byKey(const Key('reminder-explain-title'))),
        isSemantics(isHeader: true),
      );
    });

    testWidgets('QA2-F26: the list toggle shows its snackbars', (tester) async {
      final store = InMemoryReminderStore(
        storedReminders(<Reminder>[
          for (var i = 0; i < 3; i++) reminder('r$i', 6 + i, <int>[7]),
          Reminder(
            id: 'r3',
            minuteOfDay: 20 * 60,
            weekdays: <int>[7],
            enabled: false,
          ),
        ]),
      );
      final h = ReminderAppHarness(store: store);
      addTearDown(h.dispose);
      await h.pump(tester);
      // A broken device store on a toggle.
      store.failure = Exception('io');
      await tester.tap(find.byKey(const Key('reminder-switch-r0')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text("Couldn't save. Try again."),
        ),
        findsOneWidget,
      );
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      // A fourth reminder on Sunday cannot be switched on.
      store.failure = null;
      await scrollTo(tester, find.byKey(const Key('reminder-switch-r3')));
      await tester.tap(find.byKey(const Key('reminder-switch-r3')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('Sunday already has three reminders.'),
        ),
        findsOneWidget,
      );
    });
  });
}
