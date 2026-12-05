import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// SR1 on the device: the WKO-11 "get ready" countdown on the real clock,
/// across `am force-stop`, with the real SharedPreferences store and the
/// real cue and wake-lock plugins. Contract mocks, like SF3 (the development
/// project is paused).
///
///   Phase A: flutter test integration_test/sr1_get_ready_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Phase A (Arabic RTL) starts day 2 on "get ready", checks that 15 real
/// seconds (the reference's default since RP3) pass before the set starts
/// and that no active time is counted meanwhile, lets the timed warm-up
/// run a few seconds and stops for the kill. Phase B (English LTR) restores the session paused on the same set,
/// resumes into "get ready" again, uses "Start now", and checks the set
/// kept the seconds it had.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const store = SharedPreferencesWorkoutSessionStore();

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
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
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
        // No `getReadySecondsProvider` override: the shipped 15 s (RP3,
        // the reference's default, BR-01; the workout settings change it).
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    await backend.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    return container;
  }

  testWidgets('phase A: get ready on the real clock, then the set', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final container = await boot(MockBackend(), AzmLocales.arabic);
    addTearDown(container.dispose);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    // Stamped before the tap: the countdown starts inside it, so the wait
    // measured from here can only read longer than the real one.
    final started = DateTime.now();
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await tester.pump();
    expect(workout().phase, WorkoutPhase.preparing);
    expect(find.byKey(const Key('player-get-ready')), findsOneWidget);
    expect(find.text('جاهز للانطلاق'), findsOneWidget);
    mark('SR1-A-GET-READY at $started');

    await tester.pump(const Duration(seconds: 4));
    expect(workout().phase, WorkoutPhase.preparing);
    expect(workout().prepareRemainingSeconds, lessThanOrEqualTo(12));
    expect(workout().activeSeconds, 0);
    mark('SR1-A-COUNTING remaining=${workout().prepareRemainingSeconds}');

    await pumpUntil(
      tester,
      () => workout().phase == WorkoutPhase.activeWork,
      reason: 'the countdown ends by itself',
    );
    final waited = DateTime.now().difference(started).inMilliseconds;
    expect(waited, greaterThanOrEqualTo(15000), reason: '15 real seconds');
    expect(waited, lessThan(21000), reason: 'and not much more');
    expect(workout().session.stepIndex, 0);
    expect(workout().activeSeconds, lessThanOrEqualTo(1));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-work')), findsOneWidget);
    mark('SR1-A-SET-STARTED after ${waited}ms');

    await tester.pump(const Duration(seconds: 5));
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    expect(stored, isNotNull);
    expect(stored!.stepIndex, 0);
    expect(stored.stepElapsedSeconds, greaterThanOrEqualTo(4));
    mark('SR1-A-READY-FOR-KILL elapsed=${stored.stepElapsedSeconds}');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: a restored set gets ready again; Start now', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final container = await boot(MockBackend(), AzmLocales.english);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await controller.restore();
    final restored = workout();
    expect(restored.phase, WorkoutPhase.paused);
    expect(restored.resumedFromStorage, isTrue);
    expect(restored.session.stepIndex, 0);
    final kept = restored.stepElapsedSeconds;
    expect(kept, greaterThanOrEqualTo(4));
    mark('SR1-B-RESTORED elapsed=$kept');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));

    await tapReliably(
      tester,
      find.byKey(const Key('player-resume')),
      until: () => workout().phase == WorkoutPhase.preparing,
    );
    // RP3 (d031): the reference's get-ready title and the exercise.
    expect(find.text('READY TO GO!'), findsOneWidget);
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    mark('SR1-B-GET-READY-AGAIN');
    await tester.pump(const Duration(seconds: 3));

    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    expect(workout().session.stepIndex, 0);
    expect(workout().stepElapsedSeconds, greaterThanOrEqualTo(kept));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-work')), findsOneWidget);
    mark('SR1-B-SET-RESUMED elapsed=${workout().stepElapsedSeconds}');
    await tester.pump(const Duration(seconds: 3));

    await controller.abandon();
    await store.clear();
    mark('SR1-B-DONE');
  });
}
