import '../../../core/models/workout.dart';

/// The difficulty scaling rule of RFC-0004 §C.5, rule version 1, as the
/// shared vectors state it (`contracts/backend/prescription-adjustment-vectors.v1.json`
/// 1.0.0) and `private.adjusted_target()` runs it on the server.
///
/// One implementation serves the adjust-plan preview (§D.3), the offline
/// prediction of the snapshot (§C.4) and the mock's `start_workout`, so all
/// three agree with the server on the same inputs (the S18 rule). Integer
/// arithmetic only: a `numeric(8,2)` base is handled in hundredths, so the
/// half-up rounding is exact and never meets a binary fraction.
abstract final class PrescriptionAdjustmentRule {
  /// The rule version this build computes.
  static const int ruleVersion = 1;

  static const int minLevel = -2;
  static const int maxLevel = 2;

  /// Per-mille factors by level: (reps, work duration).
  static const Map<int, ({int reps, int duration})> factors =
      <int, ({int reps, int duration})>{
        -2: (reps: 600, duration: 600),
        -1: (reps: 800, duration: 800),
        0: (reps: 1000, duration: 1000),
        1: (reps: 1200, duration: 1100),
        2: (reps: 1400, duration: 1200),
      };

  static bool isValidLevel(int level) => level >= minLevel && level <= maxLevel;

  /// Why a row is not scaled at [level] other than 0, or null when it is.
  /// The values are the snapshot's `exempt` vocabulary.
  static String? exemptionFor(BlockKind blockKind, TargetKind targetKind) {
    if (blockKind == BlockKind.warmup) return 'warmup';
    if (blockKind == BlockKind.cooldown) return 'cooldown';
    if (blockKind != BlockKind.straight && blockKind != BlockKind.circuit) {
      return 'kind';
    }
    if (targetKind != TargetKind.reps && targetKind != TargetKind.duration) {
      return 'kind';
    }
    return null;
  }

  /// One target value at [level]. Null stays null; an exempt row or level 0
  /// returns [base] unchanged.
  static num? adjustedTarget({
    required int level,
    required BlockKind blockKind,
    required TargetKind targetKind,
    required num? base,
  }) {
    if (base == null || level == 0 || !isValidLevel(level)) return base;
    if (exemptionFor(blockKind, targetKind) != null) return base;
    final factor = targetKind == TargetKind.reps
        ? factors[level]!.reps
        : factors[level]!.duration;
    final baseCents = (base * 100).round();
    // round_half_up(base × factor / 1000) in whole units, for base >= 0.
    final scaledCents = ((baseCents * factor + 50000) ~/ 100000) * 100;
    final int floorCents;
    final int capCents;
    if (targetKind == TargetKind.reps) {
      floorCents = _min(baseCents, 300);
      capCents = _max(baseCents, 5000);
    } else {
      floorCents = _min(baseCents, 1000);
      capCents = _max(baseCents, _min(baseCents + 1500, 6000));
    }
    final clamped = scaledCents < floorCents
        ? floorCents
        : (scaledCents > capCents ? capCents : scaledCents);
    return clamped % 100 == 0 ? clamped ~/ 100 : clamped / 100;
  }

  /// The effective item of [item] in a [blockKind] block at [level]: both
  /// targets scaled separately, then `target_max = max(target_max,
  /// target_min)`. Sets, rest and tempo never change.
  static ItemSnapshot adjustItem({
    required int level,
    required BlockKind blockKind,
    required ItemSnapshot item,
  }) {
    if (level == 0) return item;
    num? scale(num? value) => adjustedTarget(
      level: level,
      blockKind: blockKind,
      targetKind: item.targetKind,
      base: value,
    );
    final min = scale(item.targetMin);
    var max = scale(item.targetMax);
    if (min != null && max != null && max < min) max = min;
    return ItemSnapshot(
      sortOrder: item.sortOrder,
      targetKind: item.targetKind,
      targetMin: min,
      targetMax: max,
      sets: item.sets,
      restSeconds: item.restSeconds,
      tempo: item.tempo,
      // Snapshot version 3 keeps both through scaling (CL1a).
      perSide: item.perSide,
      targetRpe: item.targetRpe,
    );
  }

  /// The version-2 snapshot of [prescription] at [level], with the
  /// `adjustment` object the server writes (rpc-workout-runtime 1.2.0,
  /// "Prescription snapshot"); level 0 returns it without one.
  static PrescriptionSnapshot adjustPrescription(
    PrescriptionSnapshot prescription, {
    required int level,
    String? adjustmentId,
    int ruleVersion = PrescriptionAdjustmentRule.ruleVersion,
  }) {
    if (level == 0) return prescription;
    final block = prescription.block;
    final base = prescription.item;
    final exempt = exemptionFor(block.kind, base.targetKind);
    return PrescriptionSnapshot(
      snapshotVersion: prescription.snapshotVersion,
      block: block,
      item: adjustItem(level: level, blockKind: block.kind, item: base),
      adjustment: SnapshotAdjustment(
        level: level,
        ruleVersion: ruleVersion,
        adjustmentId: adjustmentId,
        applied: exempt == null,
        baseTargetMin: exempt == null ? base.targetMin : null,
        baseTargetMax: exempt == null ? base.targetMax : null,
        exempt: exempt,
      ),
    );
  }

  static int _min(int a, int b) => a < b ? a : b;
  static int _max(int a, int b) => a > b ? a : b;
}
