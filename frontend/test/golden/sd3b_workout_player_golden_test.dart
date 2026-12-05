import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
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

/// Goldens for the SD3b restyle: the workout player's active-work (WKO-12/13
/// `9:14`/`14:2`), rest (WKO-16 `9:30`) and paused (WKO-14 `14:23`) states,
/// plus the completion screen (WKO-20 `14:42`). Every golden runs in Arabic
/// RTL and English LTR at 100% and 200% text scale, matching the SD3/SD3a
/// convention. The preparing (WKO-11) and instructions (WKO-15) states are
/// not built this session — see the SD3b handoff's "Known issues" — so
/// they have no golden either.
void main() {
  setUpAll(loadAzmGoldenFonts);

  /// A single signed-in container over the mocks, with the deterministic
  /// clock/store [WorkoutHarness] uses so the player and its timers render
  /// the same values every run. A separate [WorkoutHarness] would build its
  /// own, disconnected `ProviderContainer` — the app must be pumped with
  /// this same one, or the started workout is invisible to it.
  ProviderContainer signedInContainer(
    Locale locale, {
    required InMemoryWorkoutSessionStore store,
    required ManualWorkoutClock clock,
    required MockBackend backend,
  }) {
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
        workoutSessionStoreProvider.overrideWithValue(store),
        workoutClockProvider.overrideWithValue(clock),
        workoutCuePlayerProvider.overrideWithValue(RecordingWorkoutCuePlayer()),
        screenWakeProvider.overrideWithValue(RecordingScreenWake()),
        todayProvider.overrideWithValue(Fixture.startedOn),
        // SR1: these goldens capture the set and rest cards, so they start
        // without the "get ready" countdown (`sr1_get_ready_golden_test`).
        getReadySecondsProvider.overrideWithValue(0),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> pumpAtScale(
    WidgetTester tester,
    Widget app,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        // DR9 (PAR2 X10): sized from the test view, so the player's media is
        // laid out at the screen's size, not clamped to its minimum.
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: app,
      ),
    );
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('player active work ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final clock = ManualWorkoutClock();
        final backend = MockBackend(clock: () => clock.now());
        final container = signedInContainer(
          locale,
          store: InMemoryWorkoutSessionStore(),
          clock: clock,
          backend: backend,
        );
        await container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final release = await backend.fetchWorkoutRelease(
          locale: locale.languageCode,
          workoutReleaseId: MockBackend.workoutReleaseTwoId,
        );
        await controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: release!,
          contentLocale: locale.languageCode,
        );

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('player-work')),
          matchesGoldenFile(
            'goldens/sd3b_player_active_${localeLabel}_$scaleLabel.png',
          ),
        );
        // Disposed explicitly (not via `addTearDown`), matching
        // `workout_screens_test.dart`'s own convention: the framework's
        // pending-timer invariant is checked before `addTearDown` callbacks
        // run, and the active ticker must be cancelled before that.
        container.dispose();
      });

      // SF3b (DEF-17): the push-up's reps step, with the reps stepper
      // prefilled from the 8–12 target and no keyboard. Push-up is
      // bodyweight (SF3-A3): no load stepper here; one shown on a loaded
      // exercise is in `sf3_a3_bodyweight_load_test.dart`.
      testWidgets('player reps steppers ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final clock = ManualWorkoutClock();
        final backend = MockBackend(clock: () => clock.now());
        final container = signedInContainer(
          locale,
          store: InMemoryWorkoutSessionStore(),
          clock: clock,
          backend: backend,
        );
        await container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final release = await backend.fetchWorkoutRelease(
          locale: locale.languageCode,
          workoutReleaseId: MockBackend.workoutReleaseTwoId,
        );
        await controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: release!,
          contentLocale: locale.languageCode,
        );
        for (var i = 0; i < 60; i++) {
          clock.advance(const Duration(seconds: 1));
          controller.tick();
        }
        await (controller.inFlightFlush ?? Future<void>.value());

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('player-load-value')), findsNothing);
        await expectLater(
          find.byKey(const Key('player-work')),
          matchesGoldenFile(
            'goldens/sf3b_player_reps_${localeLabel}_$scaleLabel.png',
          ),
        );
        container.dispose();
      });

      testWidgets('player rest ($localeLabel, $scaleLabel%)', (tester) async {
        final clock = ManualWorkoutClock();
        final backend = MockBackend(clock: () => clock.now());
        final container = signedInContainer(
          locale,
          store: InMemoryWorkoutSessionStore(),
          clock: clock,
          backend: backend,
        );
        await container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final release = await backend.fetchWorkoutRelease(
          locale: locale.languageCode,
          workoutReleaseId: MockBackend.workoutReleaseTwoId,
        );
        await controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: release!,
          contentLocale: locale.languageCode,
        );
        // Bodyweight squat is a 60 s timed step; it completes itself and
        // starts the push-up's reps steps, per `workout_screens_test.dart`.
        for (var i = 0; i < 60; i++) {
          clock.advance(const Duration(seconds: 1));
          controller.tick();
        }
        await (controller.inFlightFlush ?? Future<void>.value());
        // Logging the first push-up set opens its 45 s rest.
        await controller.logSet(reps: 10, loadKg: 5);
        await (controller.inFlightFlush ?? Future<void>.value());

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('player-rest')),
          matchesGoldenFile(
            'goldens/sd3b_player_rest_${localeLabel}_$scaleLabel.png',
          ),
        );
        container.dispose();
      });

      testWidgets('player paused ($localeLabel, $scaleLabel%)', (tester) async {
        final clock = ManualWorkoutClock();
        final backend = MockBackend(clock: () => clock.now());
        final container = signedInContainer(
          locale,
          store: InMemoryWorkoutSessionStore(),
          clock: clock,
          backend: backend,
        );
        await container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final release = await backend.fetchWorkoutRelease(
          locale: locale.languageCode,
          workoutReleaseId: MockBackend.workoutReleaseTwoId,
        );
        await controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: release!,
          contentLocale: locale.languageCode,
        );
        await (controller.inFlightFlush ?? Future<void>.value());
        controller.pause();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('workout-player')),
          matchesGoldenFile(
            'goldens/sd3b_player_paused_${localeLabel}_$scaleLabel.png',
          ),
        );
        container.dispose();
      });

      testWidgets('workout completion ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final clock = ManualWorkoutClock();
        final backend = MockBackend(clock: () => clock.now());
        final container = signedInContainer(
          locale,
          store: InMemoryWorkoutSessionStore(),
          clock: clock,
          backend: backend,
        );
        await container.read(sessionControllerProvider.notifier).signIn();
        final enrollment = await backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        final controller = container.read(
          activeWorkoutControllerProvider.notifier,
        );
        final release = await backend.fetchWorkoutRelease(
          locale: locale.languageCode,
          workoutReleaseId: MockBackend.workoutReleaseOneId,
        );
        await controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayOne,
          release: release!,
          contentLocale: locale.languageCode,
        );
        // Day one is a single 60 s timed set: completing it finishes the
        // whole workout and its `complete_workout` sync.
        for (var i = 0; i < 60; i++) {
          clock.advance(const Duration(seconds: 1));
          controller.tick();
        }
        await (controller.inFlightFlush ?? Future<void>.value());

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        container.read(routerProvider).go(workoutSummaryLocation);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('workout-summary')),
          matchesGoldenFile(
            'goldens/sd3b_workout_completion_${localeLabel}_$scaleLabel.png',
          ),
        );
        container.dispose();
      });
    }
  }
}
