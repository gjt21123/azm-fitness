import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// SR4 on the device: "Skip exercise" and "Previous" across a block, across
/// `am force-stop`, with the real SharedPreferences store, the real clock
/// and the shipped 10 s "get ready". Contract mocks, like SR1 (the
/// development project is being restored).
///
///   Phase A: flutter test integration_test/sr4_exercise_navigation_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Day 2: warm-up squat (block 1); push-up 2 sets (block 2); a two-round
/// circuit (block 3); cool-down.
///
/// Phase A (Arabic RTL): no skip during "get ready"; skips the warm-up with
/// no question; logs push-up set 1, skips the rest, skips the exercise
/// behind the confirmation; lands on the circuit; "Previous" crosses back
/// into the push-up block onto the skipped set 2; stops for the kill. Its
/// runtime writes are held back as a phone offline would see them (as in
/// SF3), so the process-local mock of phase B, a fresh "server", receives
/// the whole replay.
/// Phase B (English LTR): restores on push-up set 2 with the same three
/// queued logs, gets ready again, re-logs set 2 as done on its own client
/// id, skips the circuit's first item, then the rest of the workout, and
/// checks the replay: one `created` per slot and server totals equal to the
/// device's.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const store = SharedPreferencesWorkoutSessionStore();
  const skipExercise = Key('player-skip-exercise');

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
        // No `getReadySecondsProvider` override: the shipped 10 s.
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

  String describe(LocalSetLog log) =>
      '${log.exerciseIndex}/${log.roundNumber}/${log.setNumber}:'
      '${log.completionState.name}';

  testWidgets('phase A: skip an exercise, go back across a block', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final container = await boot(_HeldBackRuntime(), AzmLocales.arabic);
    addTearDown(container.dispose);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await tester.pump();
    expect(workout().phase, WorkoutPhase.preparing);
    expect(find.byKey(skipExercise), findsNothing);
    mark('SR4-A-GET-READY no skip');

    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    expect(find.text('تخطَّ التمرين'), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(skipExercise),
      until: () => workout().session.stepIndex == 1,
    );
    expect(find.byType(Dialog), findsNothing);
    mark('SR4-A-SKIPPED-WARMUP step=${workout().session.stepIndex}');

    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-skip-rest')),
      until: () => workout().session.stepIndex == 3,
    );
    await tapReliably(
      tester,
      find.byKey(skipExercise),
      until: () => find.byType(Dialog).evaluate().isNotEmpty,
    );
    expect(find.text('تخطّي هذا التمرين؟'), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(const Key('dialog-confirm')),
      until: () => workout().session.stepIndex == 5,
    );
    expect(workout().currentStep!.exerciseIndex, 2, reason: 'the circuit');
    mark(
      'SR4-A-SKIPPED-PUSHUP logs='
      '${workout().session.setLogs.map(describe).join(',')}',
    );

    await tapReliably(
      tester,
      find.byKey(const Key('player-previous')),
      until: () => workout().session.stepIndex == 3,
    );
    expect(workout().currentStepLog!.completionState.name, 'skipped');
    expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
    mark('SR4-A-PREVIOUS-ACROSS-BLOCK step=3');

    expect(workout().session.startSynced, isFalse, reason: 'held back');
    expect(workout().session.pendingSetLogs, hasLength(3));
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    expect(stored!.stepIndex, 3);
    expect(stored.setLogs.map(describe), <String>[
      '0/1/1:skipped',
      '1/1/1:completed',
      '1/1/2:skipped',
    ]);
    mark(
      'SR4-A-READY-FOR-KILL ids='
      '${stored.setLogs.map((log) => log.clientSetId.substring(0, 8)).join(',')}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: restored after the kill, re-log, skip, sync once', (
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
    expect(restored.session.stepIndex, 3);
    expect(restored.session.setLogs.map(describe), <String>[
      '0/1/1:skipped',
      '1/1/1:completed',
      '1/1/2:skipped',
    ]);
    final setTwoId = restored.session.setLogs.last.clientSetId;
    mark('SR4-B-RESTORED step=3 set2=${setTwoId.substring(0, 8)}');

    // The restore replays the held-back start and the three sets into this
    // process's fresh mock before the user does anything.
    await pumpUntil(
      tester,
      () => workout().isSynced,
      reason: 'the queued replay lands',
    );
    expect(
      workout().session.setLogs.map((log) => log.outcome),
      everyElement(SetLogOutcome.created),
    );
    mark('SR4-B-REPLAYED created x3');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();

    await tapReliably(
      tester,
      find.byKey(const Key('player-resume')),
      until: () => workout().phase == WorkoutPhase.preparing,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    // RP3 (d034): the name in capitals; "Skip" under the pill.
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.stepIndex == 4,
    );
    final setTwo = workout().session.setLogs.firstWhere(
      (log) => log.exerciseIndex == 1 && log.setNumber == 2,
    );
    expect(setTwo.clientSetId, setTwoId, reason: 're-log keeps the id');
    expect(setTwo.completionState, SetCompletionState.completed);
    mark('SR4-B-RELOGGED same-id');

    await tapReliably(
      tester,
      find.byKey(const Key('player-skip-rest')),
      until: () => workout().session.stepIndex == 5,
    );
    await tapReliably(
      tester,
      find.byKey(skipExercise),
      until: () => workout().session.stepIndex == 7,
    );
    expect(find.byType(Dialog), findsNothing);
    mark('SR4-B-SKIPPED-CIRCUIT-ITEM step=7');

    expect(workout().session.setLogs.map(describe).toList(), <String>[
      '0/1/1:skipped',
      '1/1/1:completed',
      '1/1/2:completed',
      '2/1/1:skipped',
    ], reason: 'set 2 replaced in place of a second log, then the skip');

    // The rest of the workout: push-up r1, squat r2, push-up r2, cool-down.
    while (workout().isRunning) {
      await controller.skipExercise();
      await tester.pump(const Duration(milliseconds: 300));
    }
    await pumpUntil(
      tester,
      () => workout().phase == WorkoutPhase.completed && workout().isSynced,
      reason: 'the replay and the completion reach the fresh mock',
    );
    final session = workout().session;
    expect(session.setLogs, hasLength(8), reason: 'one log per set');
    expect(session.setLogs.map((log) => log.clientSetId).toSet(), hasLength(8));
    // Every slot reached the server once; set 2, re-logged on its own id
    // after the replay, was answered `updated`, never a second set.
    for (final log in session.setLogs) {
      expect(
        log.outcome,
        log.clientSetId == setTwoId
            ? SetLogOutcome.updated
            : SetLogOutcome.created,
        reason: describe(log),
      );
    }
    expect(session.failedSetLogs, isEmpty);
    final server = workout().totals;
    final device = session.localTotals;
    expect(workout().hasServerTotals, isTrue);
    expect(server.completedSets, device.completedSets);
    expect(server.skippedSets, device.skippedSets);
    expect(server.completedSets, 2);
    expect(server.skippedSets, 6);
    mark(
      'SR4-B-SYNCED server={completed: ${server.completedSets}, '
      'skipped: ${server.skippedSets}} device={completed: '
      '${device.completedSets}, skipped: ${device.skippedSets}}',
    );
    await tester.pump(const Duration(seconds: 2));

    await store.clear();
    mark('SR4-B-DONE');
  });
}

/// The contract mock with its runtime writes held back, as a phone without a
/// connection would see them (the SF3 device test's model): `start_workout`
/// and `record_set_logs` fail as network errors, so every write stays queued
/// in the session document for phase B's replay.
class _HeldBackRuntime extends MockBackend {
  static const AzmFailure _offline = AzmFailure(kind: AzmErrorKind.network);

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) async => throw _offline;

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) async => throw _offline;
}
