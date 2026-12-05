import 'package:flutter/widgets.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../core/models/workout.dart';
import '../application/active_workout_controller.dart';
import '../domain/local_workout_session.dart';
import '../domain/workout_plan.dart';
import 'workout_labels.dart';

/// Whether [exercise] is done on each side in turn (reference d034 "Each
/// Side x 10"): CL1a-F04, snapshot v3's `per_side` (rpc-workout-runtime
/// 1.5.0, RFC-0001 §D). A timed per-side set says "switch sides" halfway
/// ([switchSidesLine]); versions 1 and 2 read as false.
bool exerciseIsPerSide(PlannedExercise? exercise) =>
    exercise?.item.perSide ?? false;

/// The BCP 47 tag the voice coach speaks [locale] in.
String voiceLanguageTag(Locale locale) =>
    locale.languageCode == 'ar' ? 'ar-SA' : 'en-US';

/// PF3 (REA4 C11): the halfway line is said in timed steps this long or
/// longer.
const int halfwayCueMinSeconds = 30;

/// PF3 (REA4 C12): the coach tip is said at this second of a step.
const int coachTipSecond = 7;

/// PF3 (C12): timed steps shorter than this get no coach tip (counted
/// steps always may).
const int coachTipMinSeconds = 15;

/// PF3 (REA4 C13): the next exercise is announced this many seconds into a
/// rest...
const int restNextSecond = 1;

/// ...and only in rests this long or longer.
const int restNextMinSeconds = 10;

/// What the voice coach says for one change of the workout in flight (RP3,
/// reference F5): the exercise and its count when an exercise starts, "Go!"
/// when "get ready" ends, the rest length when a rest starts, "3, 2, 1" at
/// the end of a countdown, and a closing line when the workout completes.
/// An empty list says nothing.
///
/// PF3 adds REA4 C11–C13:
/// - halfway through a timed step of [halfwayCueMinSeconds] or more, one of
///   three encouragements (not on a per-side step, which says
///   [switchSidesLine] there instead);
/// - at [coachTipSecond], when [coachTips] is on, one of the exercise's
///   `coaching_cues` (timed steps of [coachTipMinSeconds] or more, and
///   counted steps);
/// - [restNextSecond] into a rest of [restNextMinSeconds] or more, the next
///   exercise with its count.
///
/// Pure: the player calls it from its state listener with the previous and
/// the new state, so tests check the lines without a TTS engine.
List<String> voiceLinesFor(
  ActiveWorkout? previous,
  ActiveWorkout next,
  AppL10n l10n, {
  bool coachTips = false,
}) {
  final stepChanged =
      previous == null ||
      previous.session.stepIndex != next.session.stepIndex ||
      previous.clientSessionId != next.clientSessionId;

  // The closing line, once, on a completion (not on an abandon).
  if (previous != null &&
      previous.isRunning &&
      !next.isRunning &&
      next.session.pendingCompletion?.kind == CompletionKind.complete) {
    return <String>[l10n.rp3VoiceComplete];
  }

  switch (next.phase) {
    case WorkoutPhase.preparing:
      if (previous?.phase != WorkoutPhase.preparing || stepChanged) {
        return <String>[l10n.rp3VoiceReady(_name(l10n, next.currentExercise))];
      }
      final remaining = next.prepareRemainingSeconds;
      if (remaining != null &&
          remaining >= 1 &&
          remaining <= 3 &&
          remaining != previous.prepareRemainingSeconds) {
        return <String>['$remaining'];
      }
      return const <String>[];
    case WorkoutPhase.activeWork:
      if (previous?.phase == WorkoutPhase.preparing && !stepChanged) {
        return <String>[l10n.rp3VoiceGo];
      }
      if (stepChanged) {
        return <String>[_exerciseLine(l10n, next.currentExercise)];
      }
      return <String>[
        ?_halfwayLine(previous, next, l10n),
        if (coachTips) ?_coachTip(previous, next),
        ..._countdown(previous, next),
      ];
    case WorkoutPhase.activeRest:
      if (stepChanged) {
        return <String>[
          l10n.pf3VoiceRest(next.currentStepDurationSeconds ?? 0),
        ];
      }
      return <String>[
        ?_restNextLine(previous, next, l10n),
        ..._countdown(previous, next),
      ];
    case WorkoutPhase.paused:
    case WorkoutPhase.completing:
    case WorkoutPhase.completed:
    case WorkoutPhase.abandoned:
      return const <String>[];
  }
}

/// "3", "2", "1" on the last seconds of a timed step or a rest, once each;
/// "switch sides" halfway through a per-side timed exercise.
List<String> _countdown(ActiveWorkout? previous, ActiveWorkout next) {
  final remaining = next.stepRemainingSeconds;
  if (remaining == null || previous == null) return const <String>[];
  if (remaining == previous.stepRemainingSeconds) return const <String>[];
  if (remaining >= 1 && remaining <= 3) return <String>['$remaining'];
  return const <String>[];
}

/// Whether the step in flight passed second [second] since [previous]
/// (same step, same session).
bool _crossed(ActiveWorkout? previous, ActiveWorkout next, int second) =>
    previous != null &&
    previous.clientSessionId == next.clientSessionId &&
    previous.session.stepIndex == next.session.stepIndex &&
    previous.stepElapsedSeconds < second &&
    next.stepElapsedSeconds >= second;

/// C11: one of three lines halfway through a long timed step, chosen by
/// the step's place so it varies along the workout and stays testable.
String? _halfwayLine(
  ActiveWorkout? previous,
  ActiveWorkout next,
  AppL10n l10n,
) {
  final step = next.currentStep;
  final duration = next.currentStepDurationSeconds;
  if (step == null ||
      !step.isWork ||
      duration == null ||
      duration < halfwayCueMinSeconds ||
      exerciseIsPerSide(next.currentExercise) ||
      !_crossed(previous, next, duration ~/ 2)) {
    return null;
  }
  return switch (next.session.stepIndex % 3) {
    0 => l10n.pf3VoiceHalfway1,
    1 => l10n.pf3VoiceHalfway2,
    _ => l10n.pf3VoiceHalfway3,
  };
}

/// C12: a coaching cue of the exercise in flight at [coachTipSecond]; the
/// cues are the content's own (`coaching_cues`, in the content locale), so
/// an exercise without cues says nothing.
String? _coachTip(ActiveWorkout? previous, ActiveWorkout next) {
  final step = next.currentStep;
  if (step == null || !step.isWork) return null;
  final duration = next.currentStepDurationSeconds;
  if (duration != null && duration < coachTipMinSeconds) return null;
  if (!_crossed(previous, next, coachTipSecond)) return null;
  final cues = <String>[
    for (final cue
        in next.currentExercise?.exercise?.translation?.coachingCues ??
            const <String>[])
      if (cue.trim().isNotEmpty) cue.trim(),
  ];
  if (cues.isEmpty) return null;
  return cues[next.session.stepIndex % cues.length];
}

/// C13: the next exercise and its count, [restNextSecond] into a rest of
/// [restNextMinSeconds] or more.
String? _restNextLine(
  ActiveWorkout? previous,
  ActiveWorkout next,
  AppL10n l10n,
) {
  final duration = next.currentStepDurationSeconds;
  if (duration == null ||
      duration < restNextMinSeconds ||
      !_crossed(previous, next, restNextSecond)) {
    return null;
  }
  final plan = next.plan;
  final nextWork = plan.nextWorkStepIndex(next.session.stepIndex);
  if (nextWork == null) return null;
  final upcoming = plan.exercises[plan.steps[nextWork].exerciseIndex];
  final target = _spokenTarget(l10n, upcoming.item);
  final name = _name(l10n, upcoming);
  return target.isEmpty
      ? l10n.pf3VoiceNextName(name)
      : l10n.pf3VoiceNext(name, target);
}

/// Spoken when [ActiveWorkout.stepElapsedSeconds] crosses half of a per-side
/// timed exercise; separate so the player can add it to [voiceLinesFor]'s
/// lines.
String? switchSidesLine(
  ActiveWorkout? previous,
  ActiveWorkout next,
  AppL10n l10n,
) {
  final step = next.currentStep;
  final duration = next.currentStepDurationSeconds;
  if (previous == null ||
      step == null ||
      !step.isWork ||
      duration == null ||
      next.phase != WorkoutPhase.activeWork ||
      !exerciseIsPerSide(next.currentExercise)) {
    return null;
  }
  final half = duration ~/ 2;
  if (previous.session.stepIndex == next.session.stepIndex &&
      previous.stepElapsedSeconds < half &&
      next.stepElapsedSeconds >= half) {
    return l10n.rp3VoiceSwitchSides;
  }
  return null;
}

String _name(AppL10n l10n, PlannedExercise? exercise) =>
    exercise?.displayName ?? l10n.workoutExerciseFallback;

String _exerciseLine(AppL10n l10n, PlannedExercise? exercise) {
  final target = _spokenTarget(l10n, exercise?.item);
  final name = _name(l10n, exercise);
  return target.isEmpty ? '$name.' : l10n.rp3VoiceExercise(name, target);
}

String _spokenTarget(AppL10n l10n, ItemSnapshot? item) {
  if (item == null) return '';
  final value = item.targetMin ?? item.targetMax;
  if (value == null) return '';
  return switch (item.targetKind) {
    TargetKind.reps => l10n.rp3VoiceReps(formatNumber(value)),
    TargetKind.duration => l10n.rp3VoiceSeconds(formatNumber(value)),
    TargetKind.distance => l10n.rp3VoiceMetres(formatNumber(value)),
    TargetKind.unknown => '',
  };
}
