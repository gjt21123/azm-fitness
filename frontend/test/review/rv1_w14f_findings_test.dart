import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/application/reminder_snooze.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/occurrence_planner.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/data/feedback_suggestion_store.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/reminder_app_harness.dart';
import '../support/reminder_test_support.dart';
import '../support/workout_test_harness.dart';

/// RV1 (independent W14f code review): failing reproductions of defects in
/// `docs/architecture/audits/RV1-w14f-code-review.md`. Each test asserts the
/// correct behaviour and failed on the reviewed `main`. F01 is fixed by SEC1
/// and F02–F05 by FIX1; all are regression tests now.

/// `delete_my_account` held open until the test releases it, so the user can
/// leave the screen while the deletion is in flight.
class _HeldDeletionBackend extends MockBackend {
  final Completer<void> release = Completer<void>();

  @override
  Future<void> deleteMyAccount() async {
    await release.future;
    return super.deleteMyAccount();
  }
}

void main() {
  group('RV1-F02 account deletion', () {
    const email = 'rv1@example.test';
    const deleteLocation =
        '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
        '/${AzmRoutes.profileAccountDeletePath}';

    testWidgets(
      'leaving SET-12 by a tab while the delete is in flight still ends the '
      'session',
      // RV1-F02 fixed by FIX1: now a regression test.
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final backend = _HeldDeletionBackend()..addConfirmedAccount(email);
        final container = ProviderContainer(
          overrides: <Override>[
            appConfigProvider.overrideWithValue(
              const AppConfig(
                backendMode: BackendMode.mock,
                supabaseUrl: '',
                supabasePublishableKey: '',
              ),
            ),
            mockBackendProvider.overrideWithValue(backend),
            themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
            ...reminderOverrides(
              store: InMemoryReminderStore(),
              scheduler: FakeReminderScheduler(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(sessionControllerProvider.notifier)
            .signInWithPassword(email: email, password: 'password-123');
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
        );
        await tester.pumpAndSettle();
        container.read(routerProvider).go(deleteLocation);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('account-deletion-confirm')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('account-deletion-submit')),
        );
        await tester.tap(find.byKey(const Key('account-deletion-submit')));
        await tester.pump();

        // The user taps another tab while the spinner shows (the shell's
        // NavigationBar stays tappable; PopScope only blocks back).
        container.read(routerProvider).go(AzmRoutes.homePath);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('account-deletion-submit')), findsNothing);
        backend.release.complete();
        await tester.pumpAndSettle();

        expect(backend.deletedAccounts, 1);
        // Fails today: the session stays signedIn on a deleted account.
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.signedOut,
        );
      },
    );
  });

  group('RV1-F04 and RV1-F05 reminders', () {
    test(
      'a pending snooze is dropped once the user trains that day',
      // RV1-F04 fixed by FIX1: now a regression test.
      () async {
        // Wednesday 2026-10-21, 18:00 in Riyadh: the 18:00 reminder fires.
        var now = DateTime.utc(2026, 10, 21, 15);
        final store = InMemoryReminderStore(
          storedReminders(<Reminder>[
            Reminder(
              id: 'r1',
              minuteOfDay: 18 * 60,
              weekdays: <int>[1, 2, 3, 4, 5, 6, 7],
            ),
          ]),
        );
        final scheduler = FakeReminderScheduler(enabled: true);
        final container = ProviderContainer(
          overrides: reminderOverrides(
            store: store,
            scheduler: scheduler,
            now: () => now,
          ),
        );
        addTearDown(container.dispose);
        final controller = container.read(remindersControllerProvider.notifier);
        await controller.start();

        // "Remind me in 30 min" on today's occurrence: 18:30.
        final snoozed = await snoozeReminder(
          notificationId: firstReminderNotificationId,
          actionId: reminderSnoozeActionId,
          now: now,
          clock: TzWallClock('Asia/Riyadh'),
          scheduler: scheduler,
          text: reminderNotificationTextFor(const Locale('en')),
        );
        expect(snoozed, isNotNull);
        expect(scheduler.pending.containsKey(snoozeNotificationId), isTrue);

        // 18:20: a confirmed completed workout (RFC-0002: lastTrainedOn
        // drops today's remaining reminders).
        now = DateTime.utc(2026, 10, 21, 15, 20);
        await controller.recordCompletion('s1');

        // Fails today: the snooze is kept while any future occurrence exists.
        expect(scheduler.pending.containsKey(snoozeNotificationId), isFalse);
      },
    );

    testWidgets(
      'saving an edit keeps a switched-off reminder off',
      // RV1-F05 fixed by FIX1: now a regression test.
      (tester) async {
        final h = ReminderAppHarness(
          store: InMemoryReminderStore(
            storedReminders(<Reminder>[
              Reminder(
                id: 'r1',
                minuteOfDay: 18 * 60,
                weekdays: <int>[3],
                enabled: false,
              ),
            ]),
          ),
        );
        addTearDown(h.dispose);
        await h.pump(tester);
        expect(h.scheduler.pending, isEmpty);

        // PF5: the time opens the dial; "Repeat" opens the editor.
        await tester.tap(find.text('Repeat'));
        await tester.pumpAndSettle();
        expect(find.text('Edit reminder'), findsOneWidget);
        final save = find.byKey(const Key('reminder-editor-save'));
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();

        final stored = h.container
            .read(remindersControllerProvider)
            .reminders
            .single;
        // Fails today: the editor rebuilds the reminder with enabled: true.
        expect(stored.enabled, isFalse);
        expect(h.scheduler.pending, isEmpty);
      },
    );
  });

  group('RV1-F03 feedback suggestion', () {
    test(
      'two too-hard ratings in a row put the card on the next summary',
      // RV1-F03 fixed by FIX1: now a regression test.
      () async {
        final h = WorkoutHarness(
          overrides: <Override>[
            feedbackSuggestionStoreProvider.overrideWithValue(
              InMemoryFeedbackSuggestionStore(),
            ),
          ],
        );
        addTearDown(h.dispose);
        final enrollment = await h.enroll();

        // Day 1 is one timed set: logging it completes the workout.
        Future<void> completeDayOne() async {
          await h.controller.start(
            enrollmentId: enrollment.enrollmentId,
            programDayId: Fixture.dayOne,
            release: await h.release(MockBackend.workoutReleaseOneId),
            contentLocale: 'en',
          );
          await h.settle();
          h.clock.advance(const Duration(seconds: 60));
          await h.controller.logSet(durationSeconds: 60);
          await h.settle();
        }

        for (var i = 0; i < 2; i++) {
          await completeDayOne();
          await h.controller.rateFeel(SessionFeel.tooHard);
          await h.settle();
          expect(h.workout!.session.feedback?.feel, SessionFeel.tooHard);
          await h.controller.dismiss();
          h.clock.advance(const Duration(hours: 1));
        }

        // The third summary mounts FeedbackSuggestionCard before its own
        // session is rated (asksFeel and the card share the summary). The
        // card names that session (FIX1), as the summary does.
        await completeDayOne();
        final query = FeedbackSuggestionQuery(
          enrollmentId: enrollment.enrollmentId,
          enrolledOn: Fixture.startedOn,
          currentClientSessionId: h.workout!.session.clientSessionId,
        );
        // Fails today (null): the rule starts from the newest completed
        // session, which is this unrated one.
        expect(
          await h.container.read(feedbackSuggestionProvider(query).future),
          SuggestionDirection.easier,
        );
      },
    );
  });

  group('RV1-F01 sign-out', () {
    test(
      'signing out does not keep an unsent free workout for the next account',
      // RV1-F01 fixed by SEC1 (SEC1-D03): now a regression test.
      () async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        h.backend.failNextWithKind(
          MockOperation.startFreeWorkout,
          AzmErrorKind.network,
        );
        await h.startDumbbellUpperFree();
        await h.settle();
        expect(h.workout!.session.isFree, isTrue);
        expect(h.workout!.session.startSynced, isFalse);

        await h.container.read(sessionControllerProvider.notifier).signOut();

        // Fails today: the document (no owner id) survives the sign-out and
        // its next flush replays start_free_workout under whoever signs in.
        expect(h.workout, isNull);
        expect(await h.store.load(), isNull);
      },
    );
  });
}
