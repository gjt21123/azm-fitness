import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// D-033 (closes QA-25 / gap G-17): a workout that ends with zero
/// **completed** sets is recorded as `abandoned`, never `completed`, on
/// every path that can reach a natural end with nothing logged — skipping
/// every set one by one, and SR4's "Skip exercise" run to the last exercise
/// — and stays that way on the path that already called `abandon_workout`
/// directly (ending the workout early). A workout with at least one
/// completed set is unaffected.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  /// Drives the running workout to its end with [step], never logging a
  /// completed set.
  Future<void> runToEnd(Future<void> Function() step) async {
    var guard = 0;
    while (h.workout!.isRunning && guard++ < 50) {
      if (h.workout!.currentStep?.isRest ?? false) {
        h.controller.skipRest();
      } else {
        await step();
      }
    }
    await h.settle();
    await h.controller.flush();
  }

  test('skipping every set to the end abandons the workout', () async {
    await h.startDayTwo();
    await runToEnd(h.controller.skipSet);
    final workout = h.workout!;
    expect(workout.phase, WorkoutPhase.abandoned);
    expect(workout.session.localTotals.completedSets, 0);
    expect(workout.session.abandonResult, isNotNull);
    expect(workout.session.completionResult, isNull);
  });

  test(
    'SR4: skipping every exercise to the end abandons the workout',
    () async {
      await h.startDayTwo();
      await runToEnd(h.controller.skipExercise);
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      expect(workout.session.localTotals.completedSets, 0);
      expect(workout.session.abandonResult, isNotNull);
      expect(workout.session.completionResult, isNull);
    },
  );

  test(
    'ending the workout early with nothing logged stays abandoned',
    () async {
      await h.startDayTwo();
      await h.controller.abandon();
      await h.controller.flush();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      expect(workout.session.localTotals.completedSets, 0);
    },
  );

  test('a workout with at least one completed set still completes', () async {
    await h.startDayTwo();
    await h.controller.logSet(reps: 8, loadKg: 10);
    await runToEnd(h.controller.skipSet);
    final workout = h.workout!;
    expect(workout.phase, WorkoutPhase.completed);
    expect(workout.session.localTotals.completedSets, 1);
    expect(workout.session.completionResult, isNotNull);
  });
}
