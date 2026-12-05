import '../../../app/state/unit_system.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/workout.dart';

/// The bounds and step of one player stepper (SF3b, DEF-17 + addendum A2).
///
/// The player has no keyboard: every logged value is reached with −/+ from
/// a prefilled start, and [clamp] keeps it inside [min]..[max]. A2: a typo
/// such as 108 reps for an 8–12 target (audit QA-20) can no longer be
/// produced, and "Previous" corrects a set that was logged wrongly.
class StepperRange {
  const StepperRange({required this.max, required this.step, this.min = 0});

  final num min;
  final num max;
  final num step;

  /// [value] moved into [min]..[max], rounded to two decimals so repeated
  /// decimal steps do not drift (`numeric(8,2)` on the server).
  num clamp(num value) {
    final bounded = value < min ? min : (value > max ? max : value);
    return _round(bounded);
  }

  /// One step up or down from [value], clamped.
  num increment(num value) => clamp(value + step);
  num decrement(num value) => clamp(value - step);

  bool canIncrement(num value) => value < max;
  bool canDecrement(num value) => value > min;

  static num _round(num value) {
    final rounded = (value * 100).round() / 100;
    return rounded == rounded.roundToDouble() ? rounded.round() : rounded;
  }
}

/// The ranges the player's set form uses for [item].
///
/// The primary value (reps, seconds or metres, by `target_kind`) runs from
/// 0 to `max(3 × target, floor)`, where the target is the upper bound of
/// the prescription (`target_max`, else `target_min`) and the floor keeps an
/// untargeted or very small prescription usable: 100 reps (A2's own
/// figure), 600 s, 1000 m. The result never exceeds the server's own limit
/// in `rpc-workout-runtime.v1.md` "set log" (reps 0-1000, duration 0-86400,
/// distance 0-100000). Load runs 0..1000 kg, the same contract's limit; in
/// imperial it counts in pounds, 0..2204 (SR2b, [UnitConversion.loadMax]).
///
/// Steps: 1 rep, 5 s, 10 m, 1 kg or 1 lb — one tap is one rep, and a hold
/// repeats.
class SetEntryRanges {
  const SetEntryRanges._({required this.primary, required this.load});

  factory SetEntryRanges.forItem(
    ItemSnapshot item, {
    UnitSystem unitSystem = UnitSystem.metric,
  }) {
    final target = item.targetMax ?? item.targetMin;
    final (num floor, num step, num ceiling) = switch (item.targetKind) {
      TargetKind.duration => (600, 5, 86400),
      TargetKind.distance => (1000, 10, 100000),
      TargetKind.reps || TargetKind.unknown => (100, 1, 1000),
    };
    var max = target == null ? floor : target * 3;
    if (max < floor) max = floor;
    if (max > ceiling) max = ceiling;
    return SetEntryRanges._(
      primary: StepperRange(max: max.ceil(), step: step),
      load: StepperRange(
        max: UnitConversion.loadMax(unitSystem),
        step: UnitConversion.loadStep(unitSystem),
      ),
    );
  }

  final StepperRange primary;
  final StepperRange load;
}
