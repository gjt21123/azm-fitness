import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// FW2a on the device, on contract mocks: a free workout started from
/// Discover with no enrolment, offline, across `am force-stop`, with the real
/// SharedPreferences store.
///
///   Phase A: flutter test integration_test/fw2a_free_workout_player_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Phase A (Arabic RTL) goes Discover → ready workouts → "Full body A" →
/// UI-10 → Start while `start_free_workout` fails with a network error, so
/// the session exists only on the device; it logs a set and stops for the
/// kill. Phase B (English LTR) restores the document paused with no
/// enrolment, replays `start_free_workout` on the same client id, finishes
/// the workout and shows the free summary ("More workouts", no plan
/// progress). Each `SHOT <name>` line is followed by a hold for a host
/// `adb exec-out screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const store = SharedPreferencesWorkoutSessionStore();
  const hold = Duration(seconds: 5);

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
        // The countdown is not under test here (SR1 covers it).
        getReadySecondsProvider.overrideWithValue(0),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  testWidgets('phase A: start a free workout offline from Discover', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final backend = MockBackend()
      ..failNextWithKind(MockOperation.startFreeWorkout, AzmErrorKind.network);
    final container = await boot(backend, AzmLocales.arabic);
    addTearDown(container.dispose);
    ActiveWorkout? workout() => container.read(activeWorkoutControllerProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    await revealInDiscover(
      tester,
      find.byKey(const Key('free-workouts-entry')),
    );
    await tapReliably(tester, find.byKey(const Key('free-workouts-entry')));
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(const Key('free-workout-full-body-a')),
    );
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.text('الجسم كاملاً أ'), findsOneWidget);
    await shot(tester, 'ar_free_preview');

    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => workout() != null,
    );
    await pumpUntil(
      tester,
      () => workout()!.isOffline,
      reason: 'the first start_free_workout fails offline',
    );
    expect(workout()!.session.isFree, isTrue);
    expect(workout()!.session.startSynced, isFalse);
    expect(find.byKey(const Key('player-offline')), findsOneWidget);
    mark('FW2A-A-OFFLINE-START client=${workout()!.clientSessionId}');
    await shot(tester, 'ar_free_player_offline');

    await tester.pump(const Duration(seconds: 3));
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    expect(stored, isNotNull);
    expect(stored!.isFree, isTrue);
    expect(stored.enrollmentId, isNull);
    expect(stored.programDayId, isNull);
    expect(stored.startSynced, isFalse);
    expect(stored.workoutReleaseId, FreeWorkoutFixtures.fullBodyAReleaseId);
    mark(
      'FW2A-A-READY-FOR-KILL client=${stored.clientSessionId} '
      'step=${stored.stepIndex} elapsed=${stored.stepElapsedSeconds}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: restore after the kill, replay and finish', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final backend = MockBackend();
    final container = await boot(backend, AzmLocales.english);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await controller.restore();
    final restored = workout();
    expect(restored.resumedFromStorage, isTrue);
    expect(restored.phase, WorkoutPhase.paused);
    expect(restored.session.isFree, isTrue);
    mark(
      'FW2A-B-RESTORED client=${restored.clientSessionId} '
      'elapsed=${restored.stepElapsedSeconds}',
    );
    await controller.inFlightFlush;
    expect(workout().session.startSynced, isTrue);
    final server = await backend.fetchSessionByClientId(
      restored.clientSessionId,
    );
    expect(server, isNotNull);
    expect(server!.isFree, isTrue);
    mark('FW2A-B-REPLAYED start_free_workout session=${server.id}');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(find.text('Pick up Full body A where you stopped.'), findsOneWidget);
    await shot(tester, 'en_home_resume');

    container
        .read(routerProvider)
        .go('${AzmRoutes.workoutPath}/${AzmRoutes.workoutPlayerPath}');
    await tester.pumpAndSettle();
    await shot(tester, 'en_free_player_restored');

    controller.resume();
    await controller.logSet(durationSeconds: 30);
    while (workout().isRunning) {
      if (workout().currentStep!.isRest) {
        controller.skipRest();
      } else {
        await controller.skipSet();
      }
      await tester.pump();
    }
    await controller.inFlightFlush;
    expect(workout().phase, WorkoutPhase.completed);
    expect(workout().isSynced, isTrue);
    expect(workout().session.completionResult!.enrollment, isNull);
    container
        .read(routerProvider)
        .go('${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('summary-more-workouts')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('summary-more-workouts')), findsOneWidget);
    expect(find.text('Plan progress'), findsNothing);
    await shot(tester, 'en_free_summary');
    mark('FW2A-B-DONE');
  });
}
