import '../../../core/models/workout.dart';
import 'exercise_replacement.dart' show lg1SecondsPerRep, secondsForReps;

/// RP3b (1.8.0 `p026`, `p139`/`p140`): the two ways the user may change what
/// a set asks for on this device, without touching the published content or
/// the server's prescription snapshot.
///
/// - **Edit** (the preview's "Edit" page): one target per workout item —
///   the reps of a `reps` item or the seconds of a `duration` item — chosen
///   with −/+ ([TargetEditRange]). A ranged target (`8–12`) becomes the one
///   value chosen.
/// - **Time mode** (the player's "Reps ⇄" chip): a `reps` item that supports
///   both modes ([timeModeSecondsFor]) is played as a timed set instead.
///
/// Both are applied on top of the item ([effectiveItem]); the set logs still
/// record what the user did (`record_set_logs` accepts reps or seconds for
/// any item), and the server's snapshot is never replaced.

/// The −/+ steps of the "Edit" page, by target kind.
class TargetEditRange {
  const TargetEditRange._({
    required this.min,
    required this.max,
    required this.step,
  });

  final int min;
  final int max;
  final int step;

  /// LG1 (REA4 C41): the shortest timed target the "Edit" page allows.
  static const int minEditSeconds = 10;

  /// Reps one at a time (1–100); seconds five at a time (10–600, d026's
  /// "00:30" moves by 5 s [INFERRED]; LG1, REA4 C41: the reference's edit
  /// minimum is 10 s). Null for a kind the page cannot edit (distance,
  /// unknown).
  static TargetEditRange? forKind(TargetKind kind) => switch (kind) {
    TargetKind.reps => const TargetEditRange._(min: 1, max: 100, step: 1),
    TargetKind.duration => const TargetEditRange._(
      min: minEditSeconds,
      max: 600,
      step: 5,
    ),
    TargetKind.distance || TargetKind.unknown => null,
  };

  int clamp(num value) => value.round().clamp(min, max);

  bool canIncrease(num value) => value < max;
  bool canDecrease(num value) => value > min;

  /// The next value up, snapped to the step grid (a published `12` becomes
  /// `15` for seconds, not `17`).
  int increase(num value) {
    final next = ((value ~/ step) + 1) * step;
    return clamp(next);
  }

  int decrease(num value) {
    final whole = value.round();
    final next = whole % step == 0 ? whole - step : (whole ~/ step) * step;
    return clamp(next);
  }
}

/// The value the "Edit" page starts from: the top of a ranged target, as
/// the player's count starts from the bottom (the user lowers it if needed).
num? editableTarget(ItemSnapshot item) => item.targetMax ?? item.targetMin;

/// Seconds per repetition when the item's tempo says nothing usable (LG1,
/// REA4 C8: the reference's 2 s).
const int defaultSecondsPerRep = lg1SecondsPerRep;

/// The length of [item] played in time mode, or null when the item does not
/// support both modes. Only an unloaded `reps` item does: a loaded set is
/// counted, never timed (its volume is reps × load). LG1 (REA4 C8) and
/// PF1-F03: one helper with the replace rule, [secondsForReps]: the reps
/// times the tempo's seconds per rep (`"2-0-2-0"` is 4 s), or
/// [defaultSecondsPerRep] when there is no tempo, rounded up to a multiple
/// of 5 s and kept within 10–120 s.
int? timeModeSecondsFor(ItemSnapshot item, {required bool hasExternalLoad}) {
  if (item.targetKind != TargetKind.reps || hasExternalLoad) return null;
  final reps = editableTarget(item);
  if (reps == null || reps <= 0) return null;
  return secondsForReps(
    reps,
    secondsPerRep: secondsPerRep(item.tempo) ?? defaultSecondsPerRep,
  );
}

/// The tempo's total seconds for one repetition (`"3-1-1-0"` → 5), or null
/// when the tempo is missing or not four (or three) whole numbers.
int? secondsPerRep(String? tempo) {
  if (tempo == null) return null;
  final parts = tempo.split(RegExp(r'[-/ ]+')).where((p) => p.isNotEmpty);
  if (parts.length < 3 || parts.length > 4) return null;
  var total = 0;
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null || value < 0) return null;
    total += value;
  }
  return total > 0 ? total : null;
}

/// [item] as the player plays it: [timedSeconds] (time mode) wins over
/// [target] (an edit); without either it is the item itself.
ItemSnapshot effectiveItem(
  ItemSnapshot item, {
  num? target,
  int? timedSeconds,
}) {
  if (timedSeconds != null) {
    return ItemSnapshot(
      sortOrder: item.sortOrder,
      targetKind: TargetKind.duration,
      targetMin: timedSeconds,
      targetMax: timedSeconds,
      sets: item.sets,
      restSeconds: item.restSeconds,
      tempo: item.tempo,
      // CL1a-F04: snapshot v3's flags survive an edit and time mode.
      perSide: item.perSide,
      targetRpe: item.targetRpe,
    );
  }
  if (target != null) {
    return ItemSnapshot(
      sortOrder: item.sortOrder,
      targetKind: item.targetKind,
      targetMin: target,
      targetMax: target,
      sets: item.sets,
      restSeconds: item.restSeconds,
      tempo: item.tempo,
      // CL1a-F04: snapshot v3's flags survive an edit and time mode.
      perSide: item.perSide,
      targetRpe: item.targetRpe,
    );
  }
  return item;
}
