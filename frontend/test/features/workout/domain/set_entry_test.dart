import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/domain/set_entry.dart';
import 'package:flutter_test/flutter_test.dart';

ItemSnapshot _item(TargetKind kind, {num? min, num? max}) => ItemSnapshot(
  sortOrder: 1,
  targetKind: kind,
  sets: 2,
  restSeconds: 45,
  targetMin: min,
  targetMax: max,
);

void main() {
  group('SetEntryRanges (SF3b, addendum A2)', () {
    test('reps run 0..max(3 × the upper target, 100) in steps of 1', () {
      final small = SetEntryRanges.forItem(
        _item(TargetKind.reps, min: 8, max: 12),
      );
      expect(small.primary.min, 0);
      expect(small.primary.max, 100);
      expect(small.primary.step, 1);
      expect(small.primary.clamp(108), 100, reason: 'audit QA-20');

      final large = SetEntryRanges.forItem(_item(TargetKind.reps, min: 40));
      expect(large.primary.max, 120, reason: 'target_min when no max');

      final decimal = SetEntryRanges.forItem(
        _item(TargetKind.reps, min: 8.00, max: 50.50),
      );
      expect(decimal.primary.max, 152, reason: 'rounded up to a whole rep');

      final untargeted = SetEntryRanges.forItem(_item(TargetKind.unknown));
      expect(untargeted.primary.max, 100);
    });

    test('duration and distance scale the same way, with their own floors', () {
      final plank = SetEntryRanges.forItem(_item(TargetKind.duration, min: 30));
      expect(plank.primary.max, 600);
      expect(plank.primary.step, 5);
      final wallSit = SetEntryRanges.forItem(
        _item(TargetKind.duration, min: 240, max: 300),
      );
      expect(wallSit.primary.max, 900);

      final run = SetEntryRanges.forItem(_item(TargetKind.distance, min: 400));
      expect(run.primary.max, 1200);
      expect(run.primary.step, 10);
      expect(
        SetEntryRanges.forItem(_item(TargetKind.distance)).primary.max,
        1000,
      );
    });

    test('never exceeds the server limits of rpc-workout-runtime.v1', () {
      expect(
        SetEntryRanges.forItem(_item(TargetKind.reps, min: 900)).primary.max,
        1000,
      );
      expect(
        SetEntryRanges.forItem(_item(TargetKind.duration, min: 50000))
            .primary
            .max,
        86400,
      );
      expect(
        SetEntryRanges.forItem(_item(TargetKind.distance, min: 50000))
            .primary
            .max,
        100000,
      );
    });

    test('load runs 0..1000 kg in steps of 1', () {
      final load = SetEntryRanges.forItem(_item(TargetKind.reps, min: 8)).load;
      expect(load.min, 0);
      expect(load.max, 1000);
      expect(load.step, 1);
      expect(load.clamp(-3), 0);
      expect(load.clamp(1200), 1000);
    });

    test('imperial load counts in pounds, 0..2204 in steps of 1 (SR2b)', () {
      final load = SetEntryRanges.forItem(
        _item(TargetKind.reps, min: 8),
        unitSystem: UnitSystem.imperial,
      ).load;
      expect(load.min, 0);
      expect(load.max, 2204);
      expect(load.step, 1);
      expect(load.clamp(2300), 2204);
      // The top of the lb range is still a valid load_kg (<= 1000).
      expect(UnitConversion.loadToKg(load.max, UnitSystem.imperial), 999.72);
      expect(
        UnitConversion.loadToKg(load.max + 1, UnitSystem.imperial),
        1000.17,
      );
    });

    test('the unit changes only the load range, not the primary one', () {
      final metric = SetEntryRanges.forItem(_item(TargetKind.reps, min: 8));
      final imperial = SetEntryRanges.forItem(
        _item(TargetKind.reps, min: 8),
        unitSystem: UnitSystem.imperial,
      );
      expect(imperial.primary.max, metric.primary.max);
      expect(imperial.primary.step, metric.primary.step);
    });
  });

  group('StepperRange', () {
    const range = StepperRange(max: 10, step: 1);

    test('steps up and down inside the bounds', () {
      expect(range.increment(4), 5);
      expect(range.decrement(4), 3);
      expect(range.increment(10), 10);
      expect(range.decrement(0), 0);
      expect(range.canIncrement(10), isFalse);
      expect(range.canDecrement(0), isFalse);
      expect(range.canIncrement(9), isTrue);
      expect(range.canDecrement(1), isTrue);
    });

    test('keeps a logged decimal and does not drift', () {
      const load = StepperRange(max: 1000, step: 1);
      var value = load.clamp(7.5);
      expect(value, 7.5);
      value = load.increment(value);
      expect(value, 8.5);
      num drift = 0;
      const tenth = StepperRange(max: 10, step: 0.1);
      for (var i = 0; i < 3; i++) {
        drift = tenth.increment(drift);
      }
      expect(drift, 0.3, reason: '0.1 + 0.1 + 0.1 rounds to 0.3');
      expect(load.clamp(8.0), isA<int>(), reason: 'whole values are ints');
    });
  });
}
