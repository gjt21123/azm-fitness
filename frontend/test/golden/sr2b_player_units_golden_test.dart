import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// SR2b (G-23, player half): the load stepper and the summary for a caller
/// whose profile is imperial — `Load (lb)` with 60 kg shown as 132.3, and the
/// total volume in lb — in Arabic RTL and English LTR at 100% text scale. The
/// metric renders are `sf3b_player_reps_*` and `sd3b_workout_completion_*`,
/// which this session leaves byte-identical.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<(ProviderContainer, ActiveWorkoutController)> imperialWorkout(
    Locale locale,
    ManualWorkoutClock clock,
  ) async {
    final backend = MockBackend(clock: () => clock.now());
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
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        workoutClockProvider.overrideWithValue(clock),
        workoutCuePlayerProvider.overrideWithValue(RecordingWorkoutCuePlayer()),
        screenWakeProvider.overrideWithValue(RecordingScreenWake()),
        todayProvider.overrideWithValue(Fixture.startedOn),
        getReadySecondsProvider.overrideWithValue(0),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    final profile = (await backend.fetchProfile())!;
    await backend.upsertProfilePreferences(
      locale: profile.locale,
      timezone: profile.timezone,
      unitSystem: UnitSystem.imperial,
      fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
      trainingDaysPerWeek: profile.trainingDaysPerWeek ?? 3,
      preferredSessionDurationSeconds:
          profile.preferredSessionDurationSeconds ?? 1800,
    );
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    // SF3-A3: the push-up day-2 workout this golden used before is
    // bodyweight and shows no load stepper any more; `dumbbell-upper` is the
    // one free listing the mock gives a genuinely loaded exercise
    // (`MockBackend._freeWorkoutRelease`), Premium-gated.
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'sr2b-golden',
        validFrom: clock.now().subtract(const Duration(days: 1)),
      ),
    ];
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    final release = await backend.fetchWorkoutRelease(
      locale: locale.languageCode,
      workoutReleaseId: FreeWorkoutFixtures.dumbbellUpperReleaseId,
    );
    await controller.startFree(
      release: release!,
      contentLocale: locale.languageCode,
    );
    await (controller.inFlightFlush ?? Future<void>.value());
    return (container, controller);
  }

  Future<void> pumpAtScale(WidgetTester tester, Widget app) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1)),
        child: app,
      ),
    );
  }

  for (final locale in AzmLocales.supported) {
    final localeLabel = locale.languageCode;

    testWidgets('player load stepper, imperial ($localeLabel, 100%)', (
      tester,
    ) async {
      final (container, controller) = await imperialWorkout(
        locale,
        ManualWorkoutClock(),
      );
      // 60 kg logged earlier, brought back with "Previous": it reads 132.3 lb.
      await controller.logSet(reps: 10, loadKg: 60);
      await (controller.inFlightFlush ?? Future<void>.value());
      controller.previous();

      await pumpAtScale(
        tester,
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      container.read(routerProvider).go(workoutPlayerLocation);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('player-load-value'))).data,
        '132.3',
      );
      await expectLater(
        find.byKey(const Key('player-work')),
        matchesGoldenFile(
          'goldens/sr2b_player_load_imperial_${localeLabel}_100.png',
        ),
      );
      container.dispose();
    });

    testWidgets('workout summary, imperial ($localeLabel, 100%)', (
      tester,
    ) async {
      final (container, controller) = await imperialWorkout(
        locale,
        ManualWorkoutClock(),
      );
      // 10 reps at 60 kg = 600 kg of volume = 1322.8 lb.
      await controller.logSet(reps: 10, loadKg: 60);
      await (controller.inFlightFlush ?? Future<void>.value());
      await controller.abandon();
      await (controller.inFlightFlush ?? Future<void>.value());

      await pumpAtScale(
        tester,
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();

      await expectLater(
        find.byKey(const Key('workout-summary')),
        matchesGoldenFile(
          'goldens/sr2b_workout_summary_imperial_${localeLabel}_100.png',
        ),
      );
      container.dispose();
    });
  }
}
