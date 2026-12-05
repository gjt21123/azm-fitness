import '../application/active_workout_controller.dart';

/// Paint-only progress within the current work slot, not completed work.
///
/// DR19: reference item progress uses whole elapsed percentage points. AZM
/// retains its existing set/round work slots; rests and preparation add no
/// fractional progress. The controller owns elapsed time, including pauses.
double playerMediaStepFraction(ActiveWorkout workout) {
  final step = workout.currentStep;
  if (step == null ||
      !step.isWork ||
      (workout.phase != WorkoutPhase.activeWork &&
          workout.phase != WorkoutPhase.paused)) {
    return 0;
  }
  final duration = workout.currentStepDurationSeconds;
  if (duration == null || duration <= 0) return 0;
  final percent = (workout.stepElapsedSeconds * 100 ~/ duration).clamp(0, 100);
  return percent / 100;
}
