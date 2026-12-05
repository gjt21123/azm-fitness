import '../../../app/l10n/app_localizations.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/workout.dart';

/// Localized labels shared by the preview, the player, the summary and the
/// schedule. Every enum value here is a contracted one; `unknown` gets a
/// neutral label rather than a guess.
String blockKindLabel(AppL10n l10n, BlockKind kind) => switch (kind) {
  BlockKind.warmup => l10n.blockKindWarmup,
  BlockKind.straight => l10n.blockKindStraight,
  BlockKind.circuit => l10n.blockKindCircuit,
  BlockKind.cooldown => l10n.blockKindCooldown,
  BlockKind.unknown => l10n.blockKindOther,
};

/// The item target with its unit taken from `target_kind`, never from the
/// number (`data-access.v1.md` 1.0.3, "Client-visible enum values").
/// CL1a-F04 (snapshot v3): a `per_side` item adds "each side".
String targetLabel(AppL10n l10n, ItemSnapshot item) {
  final label = _targetLabel(l10n, item);
  return item.perSide ? l10n.pf2TargetPerSide(label) : label;
}

String _targetLabel(AppL10n l10n, ItemSnapshot item) {
  final min = item.targetMin;
  final max = item.targetMax;
  switch (item.targetKind) {
    case TargetKind.reps:
      if (min != null && max != null && max != min) {
        return l10n.workoutTargetRepsRange(
          formatNumber(min),
          formatNumber(max),
        );
      }
      return l10n.workoutTargetReps(formatNumber(min ?? max ?? 0));
    case TargetKind.duration:
      return l10n.workoutTargetSeconds(formatNumber(min ?? max ?? 0));
    case TargetKind.distance:
      return l10n.workoutTargetMetres(formatNumber(min ?? max ?? 0));
    case TargetKind.unknown:
      return l10n.workoutTargetUnknown;
  }
}

/// `numeric(8,2)` values render without a trailing `.0`.
String formatNumber(num value) {
  if (value is int || value == value.roundToDouble()) {
    return value.round().toString();
  }
  return value.toString();
}

/// `m:ss`, or `h:mm:ss` past an hour.
String formatClock(int totalSeconds) {
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final rest = seconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = rest.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$minutes:$ss';
}

String scheduleDayLabel(AppL10n l10n, ProgramDayView day) =>
    l10n.scheduleWeekDay(day.weekNumber, day.dayNumber);

/// `YYYY-MM-DD` for a local date, matching `started_on`'s own format.
String formatIsoDate(DateTime date) {
  final mm = date.month.toString().padLeft(2, '0');
  final dd = date.day.toString().padLeft(2, '0');
  return '${date.year}-$mm-$dd';
}

/// The reference's way of writing an exercise name. PF1 (`p137`): 1.8.0
/// writes English names in title case ("Arm Circles") in its English UI;
/// the capitals of its Arabic captures (d120, d023) are English names in an
/// Arabic UI, which AZM never shows (an Arabic UI reads Arabic names, which
/// have no case). So every word starts with a capital and the rest is kept
/// as written ("Push-up", "RDL"); Arabic is left as it is.
String displayExerciseName(String name) => name
    .split(' ')
    .map(
      (word) => word.isEmpty
          ? word
          : word.substring(0, 1).toUpperCase() + word.substring(1),
    )
    .join(' ');

/// The target as the reference's lists and counters write it (d023, d034,
/// d035): `×16` for reps (`×8–12` for a range), `00:20` for a duration,
/// `400 m` for a distance (localized). Digits are Latin in both languages,
/// as the reference draws them. CL1a-F04: a `per_side` item adds "each
/// side" (`×10 each side`).
String compactTarget(AppL10n l10n, ItemSnapshot item) {
  final target = _compactTarget(l10n, item);
  return item.perSide ? l10n.pf2TargetPerSide(target) : target;
}

String _compactTarget(AppL10n l10n, ItemSnapshot item) {
  final min = item.targetMin;
  final max = item.targetMax;
  switch (item.targetKind) {
    case TargetKind.reps:
    case TargetKind.unknown:
      if (min != null && max != null && max != min) {
        return '×${formatNumber(min)}–${formatNumber(max)}';
      }
      return '×${formatNumber(min ?? max ?? 0)}';
    case TargetKind.duration:
      return formatTimer((min ?? max ?? 0).round());
    case TargetKind.distance:
      return l10n.workoutTargetMetres(formatNumber(min ?? max ?? 0));
  }
}

/// `mm:ss` with two-digit minutes, the reference's timer (d120 `00:11`,
/// d035 `00:22`); `h:mm:ss` past an hour.
String formatTimer(int totalSeconds) {
  final seconds = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = seconds ~/ 3600;
  final minutes = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$rest' : '$minutes:$rest';
}
