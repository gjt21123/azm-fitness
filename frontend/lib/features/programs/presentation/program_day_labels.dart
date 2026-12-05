import '../../../app/l10n/app_localizations.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/free_workout.dart' show workoutMinutesFor;
import '../../workout/presentation/workout_labels.dart';

/// DEF-13: a programme day is named by its workout ("Full body A"), not by
/// its slot ("Week 1 · Day 1"), wherever the read carries the workout
/// summary (`data-access.v1.md` 1.2.2). The slot stays the fallback for a
/// read without it (the history read) or a release with no translation.
String programDayTitle(AppL10n l10n, ProgramDayView day) {
  final title = day.workout?.title;
  return title == null || title.isEmpty ? scheduleDayLabel(l10n, day) : title;
}

/// The facts under a day's title: the slot (only when the title replaced
/// it), the estimated duration and the number of exercises, each left out
/// when the read did not carry it.
String programDayFacts(AppL10n l10n, ProgramDayView day) => <String>[
  if (programDayTitle(l10n, day) != scheduleDayLabel(l10n, day))
    scheduleDayLabel(l10n, day),
  ...programDayWorkoutFacts(l10n, day),
].join(' · ');

/// Duration and exercise count alone ("17 min · 8 exercises"), for a line
/// that already names the day.
List<String> programDayWorkoutFacts(AppL10n l10n, ProgramDayView day) {
  final workout = day.workout;
  final seconds = workout?.estimatedDurationSeconds;
  final count = workout?.exerciseCount;
  return <String>[
    if (seconds != null) l10n.coreFixWorkoutMinutes(workoutMinutes(seconds)),
    if (count != null && count > 0) l10n.coreFixExerciseCount(count),
  ];
}

/// Whole minutes for a duration in seconds, rounded up (LG1, REA4 C2:
/// [workoutMinutesFor], the free workouts' rule too).
int workoutMinutes(int seconds) => workoutMinutesFor(seconds);
