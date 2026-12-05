import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/reminder_test_support.dart';
import '../support/workout_test_harness.dart';

/// SR6b goldens: the post-workout reminder offer (RFC-0002 §8) on the
/// summary of the second confirmed completed workout, Arabic RTL and English
/// LTR at 100% and 200% text scale.
void main() {
  setUpAll(loadAzmGoldenFonts);

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final label = locale.languageCode;

      testWidgets('reminder offer on the summary ($label, $scaleLabel%)', (
        tester,
      ) async {
        ensureTimeZones();
        // One completed workout is already counted on this install.
        final store = InMemoryReminderStore(
          encodeReminderDocument(
            ReminderDocument(
              completedWorkouts: 1,
              lastCompletedSessionId: 'earlier',
            ),
          ),
        );
        final h = WorkoutHarness(
          overrides: <Override>[
            paywallOfferStoreProvider.overrideWithValue(
              InMemoryPaywallOfferStore(),
            ),
            reminderStoreProvider.overrideWithValue(store),
            reminderSchedulerProvider.overrideWithValue(
              FakeReminderScheduler(),
            ),
            reminderNowProvider.overrideWithValue(() => reminderTestNow),
            reminderWallClockProvider.overrideWithValue(
              TzWallClock('Asia/Riyadh'),
            ),
          ],
        );
        addTearDown(h.dispose);
        // The review had the first summary (SP1b-D01).
        await h.reviewPromptStore.markAsked();
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await h.enroll();
        await h.controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayOne,
          release: await h.release(MockBackend.workoutReleaseOneId),
          contentLocale: label,
        );
        for (var i = 0; i < 60; i++) {
          h.tick();
        }
        await h.settle();
        expect(h.workout!.phase, WorkoutPhase.completed);

        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: const AzmApp(),
          ),
        );
        await tester.pumpAndSettle();
        h.container.read(routerProvider).go(workoutSummaryLocation);
        await tester.pumpAndSettle();
        final offer = find.byKey(const Key('reminder-offer'));
        // At 200 % the card starts below the list's built extent.
        await tester.scrollUntilVisible(
          offer,
          300,
          // FB2a: the feel rating adds a nested scrollable; take the summary's.
          scrollable: find
              .descendant(
                of: find.byKey(const Key('workout-summary')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.ensureVisible(offer);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('paywall-offer-afterThirdWorkout')),
          findsNothing,
        );
        expect(h.container.read(paywallOfferControllerProvider).kind, isNull);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'goldens/sr6b_reminder_offer_${label}_$scaleLabel.png',
          ),
        );
      });
    }
  }
}
