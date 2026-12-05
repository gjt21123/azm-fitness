import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SR1 (WKO-11): the "get ready" countdown before the first set and before
/// the current set of a workout restored from the device. Behaviour measured
/// on the design reference in the private design analysis (BR-01),
/// with AZM's own length (10 s, the approved audit recommendation).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness(getReadySeconds: 10));
  tearDown(() => h.dispose());

  test('a workout opens on "get ready", not on the clock', () async {
    await h.startDayTwo();
    final w = h.workout!;
    expect(w.phase, WorkoutPhase.preparing);
    expect(w.prepareRemainingSeconds, 10);
    expect(w.isRunning, isTrue);
    expect(w.session.stepIndex, 0);
    expect(w.currentStep!.isWork, isTrue);
    expect(h.cues.played, isNot(contains(WorkoutCue.setStart)));
  });

  test('counts down with 3-2-1, then starts the set with "go"; no active '
      'time is counted while getting ready', () async {
    await h.startDayTwo();
    for (var i = 0; i < 9; i++) {
      h.tick();
    }
    var w = h.workout!;
    expect(w.phase, WorkoutPhase.preparing);
    expect(w.prepareRemainingSeconds, 1);
    expect(w.activeSeconds, 0);
    expect(w.stepElapsedSeconds, 0);
    expect(h.cues.played.where((c) => c == WorkoutCue.countdown), hasLength(3));

    h.tick();
    w = h.workout!;
    expect(w.phase, WorkoutPhase.activeWork);
    expect(w.prepareRemainingSeconds, isNull);
    expect(h.cues.played.last, WorkoutCue.go);
    expect(w.activeSeconds, 0);

    h.tick();
    expect(h.workout!.activeSeconds, 1);
    expect(h.workout!.stepElapsedSeconds, 1);
  });

  test('"Start now" ends the countdown at once', () async {
    await h.startDayTwo();
    h.tick(const Duration(seconds: 2));
    h.controller.startNow();
    final w = h.workout!;
    expect(w.phase, WorkoutPhase.activeWork);
    expect(w.prepareRemainingSeconds, isNull);
    expect(h.cues.played.last, WorkoutCue.setStart);
    expect(w.activeSeconds, 0, reason: 'the cut-short countdown is not work');
  });

  test('no set can be logged or skipped while getting ready', () async {
    await h.startDayTwo();
    await h.controller.skipSet();
    await h.controller.logSet(durationSeconds: 30);
    expect(h.workout!.session.setLogs, isEmpty);
    expect(h.workout!.session.stepIndex, 0);
    expect(h.workout!.previousStepIndex, isNull);
  });

  test('the start_workout answer does not cut "get ready" short', () async {
    await h.startDayTwo();
    await h.controller.flush();
    final w = h.workout!;
    expect(w.session.startSynced, isTrue);
    expect(w.phase, WorkoutPhase.preparing);
    expect(w.prepareRemainingSeconds, 10);
  });

  test(
    'pausing during "get ready" pauses; resuming counts down again',
    () async {
      await h.startDayTwo();
      h.tick(const Duration(seconds: 4));
      h.controller.pause();
      expect(h.workout!.phase, WorkoutPhase.paused);
      expect(h.workout!.prepareRemainingSeconds, isNull);

      h.tick(const Duration(seconds: 30));
      expect(h.workout!.activeSeconds, 0);

      h.controller.resume();
      expect(h.workout!.phase, WorkoutPhase.preparing);
      expect(h.workout!.prepareRemainingSeconds, 10);
    },
  );

  test(
    'a set paused mid-way in the same run resumes without "get ready"',
    () async {
      await h.startDayTwo();
      h.controller.startNow();
      h.tick(const Duration(seconds: 5));
      h.controller.pause();
      h.controller.resume();
      expect(h.workout!.phase, WorkoutPhase.activeWork);
      expect(h.workout!.stepElapsedSeconds, 5);
    },
  );

  test('a rest resumes without "get ready"', () async {
    await h.startDayTwo();
    h.controller.startNow();
    // Work through the sets until the plan reaches its first rest.
    for (var guard = 0; guard < 50; guard++) {
      final step = h.workout!.currentStep!;
      if (step.isRest) break;
      if (step.isTimed) {
        h.tick(Duration(seconds: step.durationSeconds!));
      } else {
        await h.controller.logSet(reps: 10);
      }
    }
    expect(h.workout!.phase, WorkoutPhase.activeRest);
    h.controller.pause();
    h.controller.resume();
    expect(h.workout!.phase, WorkoutPhase.activeRest);
    // The logged sets started a sync; let it land before the container goes.
    await h.settle();
  });

  test('a workout restored after a restart gets ready again on the same set, '
      'and the stored document is the one the set needs', () async {
    await h.startDayTwo();
    h.controller.startNow();
    h.tick(const Duration(seconds: 20));
    await h.controller.persistNow();

    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    var w = restarted.workout!;
    expect(w.phase, WorkoutPhase.paused);
    expect(w.resumedFromStorage, isTrue);
    expect(w.session.stepIndex, 0);
    expect(w.stepElapsedSeconds, 20);

    restarted.controller.resume();
    w = restarted.workout!;
    expect(w.phase, WorkoutPhase.preparing);
    expect(w.session.stepIndex, 0);
    expect(w.stepElapsedSeconds, 20, reason: 'the set keeps its progress');

    final stored = await restarted.store.load();
    expect(stored!.isPaused, isFalse);
    expect(stored.stepIndex, 0);
    expect(stored.stepElapsedSeconds, 20);

    for (var i = 0; i < 10; i++) {
      restarted.tick();
    }
    w = restarted.workout!;
    expect(w.phase, WorkoutPhase.activeWork);
    expect(w.stepRemainingSeconds, 40);
  });

  test(
    'a restart during "get ready" restores the first set, not lost time',
    () async {
      await h.startDayTwo();
      h.tick(const Duration(seconds: 6));
      await h.controller.persistNow();

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      expect(restarted.workout!.phase, WorkoutPhase.paused);
      expect(restarted.workout!.activeSeconds, 0);
      expect(restarted.workout!.stepElapsedSeconds, 0);
    },
  );

  test('ending the workout during "get ready" stops the countdown', () async {
    await h.startDayTwo();
    h.tick(const Duration(seconds: 3));
    await h.controller.abandon();
    final w = h.workout!;
    expect(w.phase, isNot(WorkoutPhase.preparing));
    expect(w.isRunning, isFalse);
    expect(w.prepareRemainingSeconds, isNull);
    h.tick(const Duration(seconds: 20));
    expect(h.workout!.isRunning, isFalse);
  });

  test('a length of 0 starts on the set, as before SR1', () async {
    final none = WorkoutHarness();
    addTearDown(none.dispose);
    await none.startDayTwo();
    expect(none.workout!.phase, WorkoutPhase.activeWork);
    expect(none.cues.played.last, WorkoutCue.setStart);
  });
}
