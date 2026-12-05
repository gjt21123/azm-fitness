import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// The mock backend, recording every runtime write in the order it arrives,
/// with the client set ids of each `record_set_logs` batch.
class _RecordingBackend extends MockBackend {
  _RecordingBackend({super.clock});

  final List<String> calls = <String>[];
  final List<List<SetLogInput>> batches = <List<SetLogInput>>[];

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    calls.add('start_workout');
    return super.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      startedAt: startedAt,
      substitutions: substitutions,
    );
  }

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) {
    calls.add('record_set_logs');
    batches.add(List<SetLogInput>.of(sets));
    return super.recordSetLogs(clientSessionId: clientSessionId, sets: sets);
  }

  @override
  Future<CompleteWorkoutResult> completeWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    required int activeDurationSeconds,
  }) {
    calls.add('complete_workout');
    return super.completeWorkout(
      clientSessionId: clientSessionId,
      finishedAt: finishedAt,
      activeDurationSeconds: activeDurationSeconds,
    );
  }
}

/// SR4 (gap G-02, reference BR-04): "Skip exercise" records the rest of the
/// current exercise as `skipped` with the usual `client_set_id` rules and
/// moves to the next exercise's first set; "Previous" reaches back across
/// block boundaries. No stored-document or RPC change.
///
/// Day 2 of the fixture, as steps:
///
/// ```text
///  0 warm-up squat 60 s          (block 1)
///  1 push-up set 1, 2 rest 45 s, 3 push-up set 2, 4 rest 45 s   (block 2)
///  5 squat r1, 6 rest 15 s, 7 push-up 30 s r1, 8 rest 60 s,
///  9 squat r2, 10 rest 15 s, 11 push-up 30 s r2                (circuit)
/// 12 cool-down 45 s              (block 4)
/// ```
void main() {
  late WorkoutHarness h;
  late _RecordingBackend backend;

  setUp(() {
    final clock = ManualWorkoutClock();
    backend = _RecordingBackend(clock: () => clock.now());
    h = WorkoutHarness(backend: backend, clock: clock);
  });
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  /// Warm-up done by its own timer; push-up set 1 is current and synced up
  /// to here.
  Future<void> toPushUpSetOne() async {
    await h.startDayTwo();
    await h.controller.flush();
    h.tick(const Duration(seconds: 60));
    await h.settle();
    expect(h.workout!.session.stepIndex, 1);
    expect(h.workout!.phase, WorkoutPhase.activeWork);
  }

  List<LocalSetLog> pushUpLogs() => h.workout!.session.setLogs
      .where((log) => log.exerciseIndex == 1)
      .toList();

  group('skipExercise', () {
    test('records every set of the exercise as skipped and starts the next '
        "exercise's first set", () async {
      await toPushUpSetOne();
      expect(h.workout!.canSkipExercise, isTrue);
      expect(h.workout!.currentExerciseSets, hasLength(2));
      expect(h.workout!.currentExerciseCompletedSets, 0);
      h.cues.played.clear();

      await h.controller.skipExercise();

      final workout = h.workout!;
      expect(workout.session.stepIndex, 5, reason: 'no rest in between');
      expect(workout.phase, WorkoutPhase.activeWork);
      expect(workout.currentStep!.exerciseIndex, 2);
      expect(workout.currentStep!.roundNumber, 1);
      expect(workout.currentStep!.setNumber, 1);
      expect(workout.stepElapsedSeconds, 0);
      expect(h.cues.played, <WorkoutCue>[WorkoutCue.setStart]);

      final skipped = pushUpLogs();
      expect(skipped.map((log) => log.setNumber), <int>[1, 2]);
      for (final log in skipped) {
        expect(log.completionState, SetCompletionState.skipped);
        expect(log.roundNumber, 1);
        expect(log.workoutItemId, 'c1000000-0000-4000-8000-000000000042');
        expect(log.reps, isNull);
        expect(log.durationSeconds, isNull);
        expect(log.loadKg, isNull);
        expect(log.performedAt, h.clock.now());
      }
      expect(
        skipped.map((log) => log.clientSetId).toSet(),
        hasLength(2),
        reason: 'one new client id per slot',
      );

      // Persisted before the sync: a kill now loses nothing.
      final stored = await h.store.load();
      expect(stored!.stepIndex, 5);
      expect(
        stored.setLogs.map((log) => log.clientSetId),
        workout.session.setLogs.map((log) => log.clientSetId),
      );
    });

    test('keeps a completed set and skips only the remaining ones', () async {
      await toPushUpSetOne();
      await h.controller.logSet(reps: 10, loadKg: 5);
      h.controller.skipRest();
      final done = pushUpLogs().single;
      expect(h.workout!.currentStep!.setNumber, 2);
      expect(h.workout!.currentExerciseCompletedSets, 1);

      await h.controller.skipExercise();

      final logs = pushUpLogs();
      expect(logs, hasLength(2));
      final first = logs.firstWhere((log) => log.setNumber == 1);
      expect(first.clientSetId, done.clientSetId);
      expect(first.completionState, SetCompletionState.completed);
      expect(first.reps, 10);
      expect(first.loadKg, 5);
      final second = logs.firstWhere((log) => log.setNumber == 2);
      expect(second.completionState, SetCompletionState.skipped);
      expect(second.clientSetId, isNot(done.clientSetId));
      expect(h.workout!.session.stepIndex, 5);
    });

    test('after "Previous", a set already logged is kept, never overwritten '
        'or deleted', () async {
      await toPushUpSetOne();
      await h.controller.logSet(reps: 10);
      h.controller.skipRest();
      await h.controller.logSet(reps: 9);
      await h.settle();
      final before = pushUpLogs();
      expect(h.workout!.session.stepIndex, 4, reason: 'rest after set 2');

      h.controller.previous();
      expect(h.workout!.session.stepIndex, 3);
      expect(h.workout!.currentStepLog, isNotNull);
      await h.controller.skipExercise();
      await h.settle();

      final after = pushUpLogs();
      expect(after.map((log) => log.clientSetId), <String>[
        for (final log in before) log.clientSetId,
      ]);
      expect(after.map((log) => log.reps), <int?>[10, 9]);
      expect(
        after.every((log) => log.completionState.name == 'completed'),
        isTrue,
      );
      expect(h.workout!.session.stepIndex, 5);
    });

    test('replays start, then the skipped sets in set order, once: a replay '
        'on the same client ids answers unchanged', () async {
      await toPushUpSetOne();
      final skipping = h.controller.skipExercise();
      // Captured before the sync answers: what the device would hold had it
      // been killed with the batch in flight.
      final unsent = h.workout!.session;
      await skipping;
      expect(unsent.pendingSetLogs.map((log) => log.setNumber), <int>[1, 2]);
      await h.settle();

      expect(backend.calls, <String>[
        'start_workout',
        'record_set_logs', // the warm-up
        'record_set_logs', // the skipped push-ups
      ]);
      final batch = backend.batches.last;
      expect(batch.map((input) => input.setNumber), <int>[1, 2]);
      expect(
        batch.map((input) => input.clientSetId),
        unsent.pendingSetLogs.map((log) => log.clientSetId),
      );
      expect(
        batch.every((i) => i.completionState == SetCompletionState.skipped),
        isTrue,
      );
      expect(pushUpLogs().map((log) => log.outcome), <SetLogOutcome?>[
        SetLogOutcome.created,
        SetLogOutcome.created,
      ]);

      // The kill: the device restarts from the document saved before the
      // answer and replays the same batch.
      await h.store.save(unsent);
      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      await restarted.controller.flush();
      expect(backend.batches.last.map((input) => input.clientSetId), <String>[
        for (final log in unsent.pendingSetLogs) log.clientSetId,
      ]);
      final replayed = restarted.workout!.session.setLogs
          .where((log) => log.exerciseIndex == 1)
          .toList();
      expect(replayed.map((log) => log.outcome), <SetLogOutcome?>[
        SetLogOutcome.unchanged,
        SetLogOutcome.unchanged,
      ]);
      expect(restarted.workout!.session.failedSetLogs, isEmpty);
      expect(restarted.workout!.syncState, WorkoutSyncState.synced);
    });

    test('in a circuit it skips the item for this round only', () async {
      await toPushUpSetOne();
      await h.controller.skipExercise();
      expect(h.workout!.session.stepIndex, 5);
      expect(h.workout!.currentExerciseSets, hasLength(1));

      await h.controller.skipExercise();
      expect(h.workout!.session.stepIndex, 7, reason: 'next item, round 1');
      await h.controller.skipExercise();
      expect(h.workout!.session.stepIndex, 9, reason: 'round 2 comes back');
      expect(h.workout!.currentStep!.exerciseIndex, 2);
      expect(h.workout!.currentStep!.roundNumber, 2);

      final circuit = h.workout!.session.setLogs
          .where((log) => log.exerciseIndex >= 2)
          .map((log) => '${log.exerciseIndex}/${log.roundNumber}')
          .toList();
      expect(circuit, <String>['2/1', '3/1']);
    });

    test('skipping the last exercise completes the workout; server totals '
        'match the device', () async {
      await toPushUpSetOne();
      while (h.workout!.isRunning) {
        await h.controller.skipExercise();
      }
      await h.settle();
      await h.controller.flush();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.completed);
      expect(workout.hasServerTotals, isTrue);
      expect(workout.totals.completedSets, 1, reason: 'the warm-up');
      expect(workout.totals.skippedSets, 7);
      expect(workout.session.localTotals.skippedSets, 7);
      expect(backend.calls.last, 'complete_workout');
      expect(
        backend.calls.where((call) => call == 'start_workout'),
        hasLength(1),
      );
    });

    test(
      'does nothing on a rest, or on a step the player already left',
      () async {
        await toPushUpSetOne();
        await h.controller.logSet(reps: 10);
        expect(h.workout!.phase, WorkoutPhase.activeRest);
        expect(h.workout!.canSkipExercise, isFalse);
        final logs = h.workout!.session.setLogs.length;
        await h.controller.skipExercise();
        expect(h.workout!.session.stepIndex, 2);
        expect(h.workout!.session.setLogs, hasLength(logs));

        h.controller.skipRest();
        await h.controller.skipExercise(fromStep: 1);
        expect(h.workout!.session.stepIndex, 3, reason: 'stale request');
        expect(h.workout!.session.setLogs, hasLength(logs));
      },
    );

    test(
      'works paused like "Skip set" and resumes on the next exercise',
      () async {
        await toPushUpSetOne();
        h.controller.pause();
        expect(h.workout!.canSkipExercise, isTrue);
        await h.controller.skipExercise();
        expect(h.workout!.phase, WorkoutPhase.activeWork);
        expect(h.workout!.session.isPaused, isFalse);
        expect(h.workout!.session.stepIndex, 5);
      },
    );

    test('survives a restart', () async {
      await toPushUpSetOne();
      await h.controller.skipExercise();
      await h.settle();
      final ids = pushUpLogs().map((log) => log.clientSetId).toList();

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      final restored = restarted.workout!;
      expect(restored.phase, WorkoutPhase.paused);
      expect(restored.session.stepIndex, 5);
      expect(
        restored.session.setLogs
            .where((log) => log.exerciseIndex == 1)
            .map((log) => log.clientSetId),
        ids,
      );
    });
  });

  group('skipExercise with "get ready" (SR1)', () {
    late WorkoutHarness g;

    setUp(() {
      g = WorkoutHarness(getReadySeconds: 10);
    });
    tearDown(() async {
      await g.settle();
      g.dispose();
    });

    test('is refused while preparing', () async {
      await g.startDayTwo();
      expect(g.workout!.phase, WorkoutPhase.preparing);
      expect(g.workout!.canSkipExercise, isFalse);
      await g.controller.skipExercise();
      expect(g.workout!.phase, WorkoutPhase.preparing);
      expect(g.workout!.session.stepIndex, 0);
      expect(g.workout!.session.setLogs, isEmpty);
    });

    test(
      'paused in "get ready", a skip leaves the countdown for good',
      () async {
        await g.startDayTwo();
        g.controller.pause();
        await g.controller.skipExercise();
        expect(g.workout!.phase, WorkoutPhase.activeWork);
        expect(g.workout!.session.stepIndex, 1);

        g.controller.pause();
        g.controller.resume();
        expect(
          g.workout!.phase,
          WorkoutPhase.activeWork,
          reason: 'a set paused in the same run resumes without "get ready"',
        );
      },
    );
  });

  group('previous across blocks', () {
    test('from the first set of a block back to the last set of the block '
        'before; re-logging it keeps its client id', () async {
      await toPushUpSetOne();
      await h.controller.skipExercise();
      await h.settle();
      expect(h.workout!.session.stepIndex, 5);
      expect(h.workout!.previousStepIndex, 3, reason: 'push-up set 2');
      final skipped = pushUpLogs().firstWhere((log) => log.setNumber == 2);

      h.controller.previous();
      expect(h.workout!.session.stepIndex, 3);
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.currentStepLog!.clientSetId, skipped.clientSetId);

      await h.controller.logSet(reps: 8);
      await h.settle();
      final relogged = pushUpLogs().firstWhere((log) => log.setNumber == 2);
      expect(relogged.clientSetId, skipped.clientSetId);
      expect(relogged.completionState, SetCompletionState.completed);
      expect(relogged.outcome, SetLogOutcome.updated);
      expect(pushUpLogs(), hasLength(2), reason: 'nothing deleted or doubled');
      expect(h.workout!.session.stepIndex, 4, reason: 'its rest follows');
    });

    test('reaches the warm-up block; never from the first step, paused or '
        'preparing', () async {
      await toPushUpSetOne();
      expect(h.workout!.previousStepIndex, 0);
      h.controller.pause();
      expect(h.workout!.previousStepIndex, isNull);
      h.controller.resume();
      h.controller.previous();
      expect(h.workout!.session.stepIndex, 0);
      expect(h.workout!.previousStepIndex, isNull, reason: 'first step');
    });
  });
}
