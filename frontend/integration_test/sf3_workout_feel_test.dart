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
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// SF3 on the device: "+20 s" and "Previous" across `am force-stop`, with
/// the real SharedPreferences store, the real clock and the real cue and
/// wake-lock plugins (tones on the media stream, haptics, keep-screen-on).
///
/// Two phases in two processes, like the S15 pair:
///
///   Phase A: flutter test integration_test/sf3_workout_feel_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Phase A starts day 2, lets the 60 s warm-up run out (the 3-2-1 and the
/// set-start cue), logs push-up set 1, extends the rest by 20 s and stops
/// mid-rest. Its runtime writes are held back (the start and the sets fail
/// as a network error would), so after the kill the process-local mock of
/// phase B — a fresh "server" — receives the full replay, and its totals can
/// be compared with the device's own (the S18 rule).
///
/// Phase B restores the session paused mid-rest with the extension intact,
/// uses "Previous" to correct set 1 (re-logged, not duplicated), lets one
/// rest run out by itself (3-2-1, "go"), finishes the workout, and compares
/// the server's totals with the device's.
///
/// This runs on the contract mocks, not the development project: the
/// development Supabase host was unreachable (NXDOMAIN) on 2026-10-16. The
/// same flow against the real project is recorded NOT_RUN in the SF3
/// handoff.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const store = SharedPreferencesWorkoutSessionStore();

  Future<ProviderContainer> boot(MockBackend backend) async {
    final container = ProviderContainer(
      overrides: <Override>[
        // SR1: written before the "get ready" countdown; its timings start on
        // the first set (sr1_get_ready_test.dart covers the countdown).
        getReadySecondsProvider.overrideWithValue(0),
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        // The fixture enrollment starts on 2026-09-02, so day 1 is "today".
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
      ],
    );
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await container.read(sessionControllerProvider.notifier).signIn();
    // The first enrollment of a fresh mock reuses the contract fixture, so
    // both processes see the same enrollment id.
    await backend.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    return container;
  }

  testWidgets('phase A: extend a rest, then leave it for the kill', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final backend = _HeldBackRuntime();
    final container = await boot(backend);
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
    mark('PHASE-A-STARTED (set-start cue) at ${_now()}');
    expect(workout().session.startSynced, isFalse, reason: 'held back');

    // The 60 s warm-up runs out on the real clock: 3-2-1, then push-up.
    await pumpUntil(
      tester,
      () => workout().session.stepIndex == 1,
      reason: 'the warm-up countdown ends',
    );
    await tester.pumpAndSettle();
    mark('PHASE-A-WARMUP-DONE (3-2-1) at ${_now()}');

    await setStepper(tester, 'player-primary', 10);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );
    mark('PHASE-A-REST (rest-start cue) at ${_now()}');
    await tester.pump(const Duration(seconds: 3));

    await tapReliably(
      tester,
      find.byKey(const Key('player-extend-rest')),
      until: () => workout().session.restExtensionSeconds == 20,
    );
    final remaining = workout().stepRemainingSeconds!;
    expect(remaining, greaterThan(45), reason: 'the extension applies');
    expect(find.text('Rest extended by 20 s'), findsOneWidget);
    mark('PHASE-A-EXTENDED remaining=$remaining');

    // Everything the user did is on the device, nothing on the server.
    final stored = await store.load();
    expect(stored, isNotNull);
    expect(stored!.restExtensionSeconds, 20);
    expect(stored.setLogs, hasLength(2));
    expect(stored.pendingSetLogs, hasLength(2));
    await tester.pump(const Duration(seconds: 2));
    mark('PHASE-A-READY-FOR-KILL');
  });

  testWidgets('phase B: restore mid-rest, previous, finish, compare', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final backend = MockBackend();
    final container = await boot(backend);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await controller.restore();
    final restored = workout();
    expect(restored.phase, WorkoutPhase.paused);
    expect(restored.currentStep!.isRest, isTrue);
    expect(restored.session.restExtensionSeconds, 20);
    expect(restored.stepRemainingSeconds, greaterThan(45));
    mark('PHASE-B-RESTORED remaining=${restored.stepRemainingSeconds}');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => !workout().session.hasUnsyncedWork,
      reason: 'the held-back start and sets replay',
    );
    expect(workout().session.startSynced, isTrue);
    expect(find.text('Rest extended by 20 s'), findsOneWidget);

    await tapReliably(
      tester,
      find.byKey(const Key('player-resume')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );

    // "Previous" corrects push-up set 1: back, prefilled, re-logged.
    final firstSet = workout().session.setLogs.last;
    await tapReliably(
      tester,
      find.byKey(const Key('player-previous')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('player-primary-value'))).data,
      '10',
      reason: 'prefilled with what was logged',
    );
    await setStepper(tester, 'player-primary', 12);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );
    await pumpUntil(
      tester,
      () => !workout().session.hasUnsyncedWork,
      reason: 'the correction syncs',
    );
    final corrected = workout().session.setLogs.firstWhere(
      (log) => log.clientSetId == firstSet.clientSetId,
    );
    expect(corrected.reps, 12);
    expect(corrected.outcome, SetLogOutcome.updated);
    expect(workout().session.restExtensionSeconds, 0, reason: 'fresh rest');
    mark('PHASE-B-PREVIOUS-CORRECTED (updated, same client id)');

    // This rest runs out by itself: 3-2-1, then "go".
    await pumpUntil(
      tester,
      () => workout().phase == WorkoutPhase.activeWork,
      reason: 'the rest runs out',
    );
    mark('PHASE-B-REST-RAN-OUT (go) at ${_now()}');

    // The Sounds switch silences the tones, not the haptics: push-up set 2
    // is logged with it off (rest-start haptic, no tone), then it is back on.
    final sounds = container.read(soundEnabledControllerProvider.notifier);
    await sounds.select(false);
    mark('PHASE-B-SOUNDS-OFF at ${_now()}');
    final setTwo = workout().session.stepIndex;
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().session.stepIndex != setTwo,
    );
    await tester.pump(const Duration(seconds: 2));
    await sounds.select(true);
    mark('PHASE-B-SOUNDS-ON at ${_now()}');

    // The rest of the workout: log reps, skip rests, let timed sets run.
    var guard = 0;
    while (workout().isRunning && guard++ < 40) {
      await tester.pumpAndSettle();
      final step = workout().currentStep!;
      final index = workout().session.stepIndex;
      if (step.isRest) {
        await tapReliably(
          tester,
          find.byKey(const Key('player-skip-rest')),
          until: () =>
              !workout().isRunning || workout().session.stepIndex != index,
        );
      } else if (step.isTimed) {
        await pumpUntil(
          tester,
          () => !workout().isRunning || workout().session.stepIndex != index,
          reason: 'a timed set runs out',
        );
      } else {
        await tapReliably(
          tester,
          find.byKey(const Key('player-log-set')),
          until: () =>
              !workout().isRunning || workout().session.stepIndex != index,
        );
      }
    }
    await pumpUntil(
      tester,
      () => workout().phase == WorkoutPhase.completed && workout().isSynced,
      reason: 'the completion syncs',
    );
    await tester.pumpAndSettle();
    mark('PHASE-B-COMPLETED (complete cue) at ${_now()}');

    // The S18 rule: the server's totals equal the device's.
    final done = workout();
    final server = done.session.completionResult!.totals;
    final device = done.session.localTotals;
    mark('PHASE-B-TOTALS server=${server.toJson()} device=${device.toJson()}');
    expect(server.toJson(), device.toJson());
    expect(
      done.session.setLogs.where(
        (log) =>
            log.exerciseIndex == firstSet.exerciseIndex &&
            log.roundNumber == firstSet.roundNumber &&
            log.setNumber == firstSet.setNumber,
      ),
      hasLength(1),
      reason: 'previous never duplicated a set',
    );
    await tester.pump(const Duration(seconds: 3));
  });
}

/// The contract mock with its runtime writes held back, as a phone without a
/// connection would see them: `start_workout` and `record_set_logs` fail as
/// network errors, so every write stays queued in the session document.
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

/// Device wall-clock time, to line marks up with `dumpsys audio` and
/// `dumpsys vibrator_manager`.
String _now() => DateTime.now().toIso8601String().substring(11, 23);
