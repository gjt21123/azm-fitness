import 'dart:convert';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/programs/application/program_controller.dart'
    show todayProvider;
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
import '../support/workout_test_harness.dart';

/// An onboarded account whose history already holds a completed workout:
/// a returning user (ADR-0009 §5 rule 4).
class _ReturningBackend extends MockBackend {
  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async =>
      <WorkoutSessionSummary>[
        WorkoutSessionSummary(
          id: 'history-0',
          clientSessionId: 'history-client-0',
          planDayId: Fixture.dayOne,
          status: WorkoutSessionStatus.completed,
          startedAt: DateTime.utc(2026, 8, 1),
        ),
      ];
}

/// SP1b goldens, Arabic RTL and English LTR: the two soft offers of
/// ADR-0009 §5 — rule 3 on the workout summary after the third completed
/// workout, rule 4 on Home right after a returning user's onboarding.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<void> pumpApp(WidgetTester tester, ProviderContainer c) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('soft offer on Home after onboarding ($label)', (tester) async {
      final c = ProviderContainer(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(
            const AppConfig(
              backendMode: BackendMode.mock,
              supabaseUrl: '',
              supabasePublishableKey: '',
            ),
          ),
          mockBackendProvider.overrideWithValue(_ReturningBackend()),
          todayProvider.overrideWithValue(DateTime(2026, 11, 9)),
          paywallOfferStoreProvider.overrideWithValue(
            InMemoryPaywallOfferStore(),
          ),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        ],
      );
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(locale);
      await c.read(sessionControllerProvider.notifier).signIn();
      await c
          .read(paywallOfferControllerProvider.notifier)
          .onOnboardingFinished();
      await pumpApp(tester, c);
      expect(find.byKey(const Key('paywall-offer-onboardingEnd')), findsOne);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1b_offer_home_$label.png'),
      );
    });

    testWidgets('soft offer on the third workout summary ($label)', (
      tester,
    ) async {
      final h = WorkoutHarness(
        overrides: <Override>[
          paywallOfferStoreProvider.overrideWithValue(
            InMemoryPaywallOfferStore(),
          ),
          // SR6b: the real reminder offer gate runs on this summary; it must
          // not reach the plugin channels (it does not take summary #3 here:
          // only this summary's completion is counted).
          // RP3b: the device has seen two completed workouts and SR6b's
          // offer already (it took summary #2), as the app's own triggers
          // would have recorded; the first-workout sheet stays closed.
          reminderStoreProvider.overrideWithValue(
            InMemoryReminderStore(
              jsonEncode(
                ReminderDocument(
                  completedWorkouts: 2,
                  offerShown: true,
                ).toJson(),
              ),
            ),
          ),
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        ],
      );
      addTearDown(h.dispose);
      // The review already had its summary (SP1b-D01).
      await h.reviewPromptStore.markAsked();
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      for (var n = 0; n < 3; n++) {
        if (h.workout != null) await h.controller.dismiss();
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
      }
      expect(h.workout!.phase, WorkoutPhase.completed);

      await pumpApp(tester, h.container);
      h.container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
      final offer = find.byKey(const Key('paywall-offer-afterThirdWorkout'));
      // FB2a: "How did that feel?" sits above the offer; scroll to build it.
      await tester.scrollUntilVisible(
        offer,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(offer);
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1b_offer_summary_$label.png'),
      );
    });
  }
}
