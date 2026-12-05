import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/custom_workouts/data/custom_workouts_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// CW1b-2 on the device (awaiting device: DV3), RFC-0008 §G's client test:
/// create → run offline → force-stop → replay → history, on the contract
/// mock and the real SharedPreferences stores.
///
///   Phase A: flutter test integration_test/cw1b2_custom_run_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Phase A (Arabic RTL) builds «تمرين مخصص 1» in the builder, opens its
/// preview and starts it while `start_custom_workout` fails with a network
/// error, so the session exists only on the device with its start payload;
/// it logs a set and stops for the kill. Phase B (English LTR) restores the
/// document paused, replays `start_custom_workout` with the same client id
/// and items, finishes the run and finds it in History with the Custom
/// chip. The mock's memory dies with the process, so phase B's server
/// holds no definition: the run is stored without one (rpc-workout-runtime
/// 1.4.0 step 10) and the row says "This workout was deleted" on tap, the
/// deleted-definition case. Each `SHOT <name>` line is followed by a hold
/// for a host `adb exec-out screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const store = SharedPreferencesWorkoutSessionStore();
  const customStore = SharedPreferencesCustomWorkoutsStore();
  const hold = Duration(seconds: 5);
  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;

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

  Future<void> tap(WidgetTester tester, String key) =>
      tapReliably(tester, find.byKey(Key(key)));

  testWidgets('phase A: build a custom workout and start it offline', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    await customStore.clear();
    final backend = MockBackend();
    final container = await boot(backend, AzmLocales.arabic);
    addTearDown(container.dispose);
    ActiveWorkout? workout() => container.read(activeWorkoutControllerProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.customWorkoutsPath);
    await tester.pumpAndSettle();

    await tap(tester, 'custom-create');
    await tap(tester, 'custom-add-toggle-recommended-$squat');
    await tap(tester, 'custom-add-toggle-recommended-$plank');
    await tap(tester, 'custom-add-submit');
    expect(find.text('تمرين مخصص 1'), findsOneWidget);
    await tap(tester, 'custom-builder-save');
    await tap(tester, 'custom-safety-ack');
    final id = (await backend.fetchCustomWorkouts()).single.id;

    await tap(tester, 'custom-card-$id');
    expect(find.byKey(const Key('custom-preview')), findsOneWidget);
    expect(find.text('من تصميمك · لم يراجعه مدرب'), findsOneWidget);
    await shot(tester, 'ar_custom_preview');

    backend.failNextWithKind(
      MockOperation.startCustomWorkout,
      AzmErrorKind.network,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => workout() != null,
    );
    await pumpUntil(
      tester,
      () => workout()!.isOffline,
      reason: 'the first start_custom_workout fails offline',
    );
    expect(workout()!.session.isCustom, isTrue);
    expect(workout()!.session.startSynced, isFalse);
    expect(find.byKey(const Key('player-offline')), findsOneWidget);
    await shot(tester, 'ar_custom_player_offline');

    await container
        .read(activeWorkoutControllerProvider.notifier)
        .logSet(reps: 10);
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    expect(stored, isNotNull);
    expect(stored!.isCustom, isTrue);
    expect(stored.customTitle, 'تمرين مخصص 1');
    expect(stored.customWorkoutId, id);
    expect(stored.customItems, hasLength(2));
    expect(stored.startSynced, isFalse);
    mark(
      'CW1B2-A-READY-FOR-KILL client=${stored.clientSessionId} '
      'items=${stored.customItems.length}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: restore after the kill, replay, finish, history', (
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
    expect(restored.session.isCustom, isTrue);
    await controller.inFlightFlush;
    expect(workout().session.startSynced, isTrue);
    expect(backend.customStartCalls, hasLength(1));
    expect(
      backend.customStartCalls.single.map((item) => item.toJson()).toList(),
      restored.session.customItems.map((item) => item.toJson()).toList(),
    );
    mark('CW1B2-B-REPLAYED start_custom_workout');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container
        .read(routerProvider)
        .go('${AzmRoutes.workoutPath}/${AzmRoutes.workoutPlayerPath}');
    await tester.pumpAndSettle();
    await shot(tester, 'en_custom_player_restored');

    controller.resume();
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
    await controller.dismiss();

    container
        .read(routerProvider)
        .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
    final row = (await backend.fetchSessionHistory()).single;
    expect(row.isCustom, isTrue);
    expect(row.customTitle, 'تمرين مخصص 1');
    expect(find.byKey(Key('history-custom-chip-${row.id}')), findsOneWidget);
    await shot(tester, 'en_history_custom_row');
    await tapReliably(tester, find.byKey(Key('history-session-${row.id}')));
    expect(find.text('This workout was deleted.'), findsOneWidget);
    mark('CW1B2-B-HISTORY session=${row.id}');
  });
}
