import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/domain/prescription_adjustment.dart';
import 'package:flutter_test/flutter_test.dart';

/// RFC-0004 §C.5 in `lib/`: the rule the adjust-plan preview, the offline
/// prediction and the mock's `start_workout` share, checked against every
/// case of the backend-owned vectors (`T-180` on the server), so the client
/// and the server agree on the same inputs (the S18 rule).
void main() {
  final fixture = jsonDecode(
    File('../contracts/backend/prescription-adjustment-vectors.v1.json')
        .readAsStringSync(),
  ) as Map<String, dynamic>;

  BlockKind block(String value) => switch (value) {
    'warmup' => BlockKind.warmup,
    'straight' => BlockKind.straight,
    'circuit' => BlockKind.circuit,
    'cooldown' => BlockKind.cooldown,
    _ => BlockKind.unknown,
  };

  TargetKind target(String value) => switch (value) {
    'reps' => TargetKind.reps,
    'duration' => TargetKind.duration,
    'distance' => TargetKind.distance,
    _ => TargetKind.unknown,
  };

  test('the factors are the fixture\'s, for rule version 1', () {
    expect(fixture['rule_version'], PrescriptionAdjustmentRule.ruleVersion);
    final factors = fixture['factors_permille'] as Map<String, dynamic>;
    for (final entry in PrescriptionAdjustmentRule.factors.entries) {
      final row = factors['${entry.key}'] as Map<String, dynamic>;
      expect(row['reps'], entry.value.reps, reason: 'reps at ${entry.key}');
      expect(
        row['duration'],
        entry.value.duration,
        reason: 'duration at ${entry.key}',
      );
    }
  });

  test('all 45 shared vectors are reproduced by the lib rule', () {
    final cases = fixture['cases'] as List<dynamic>;
    expect(cases, hasLength(45));
    for (final raw in cases) {
      final c = raw as Map<String, dynamic>;
      expect(
        PrescriptionAdjustmentRule.adjustedTarget(
          level: c['level'] as int,
          blockKind: block(c['block_kind'] as String),
          targetKind: target(c['target_kind'] as String),
          base: c['base'] as int,
        ),
        c['expected'],
        reason: c['id'] as String,
      );
    }
  });

  test(
    'a numeric(8,2) base rounds half up exactly, never through a double',
    () {
      // 12.5 × 1.2 = 15.0 reps.
      expect(
        PrescriptionAdjustmentRule.adjustedTarget(
          level: 1,
          blockKind: BlockKind.straight,
          targetKind: TargetKind.reps,
          base: 12.5,
        ),
        15,
      );
      // 22.5 s × 0.8 = 18 s; 21.25 s × 1.2 = 25.5 → 26 s.
      expect(
        PrescriptionAdjustmentRule.adjustedTarget(
          level: -1,
          blockKind: BlockKind.straight,
          targetKind: TargetKind.duration,
          base: 22.5,
        ),
        18,
      );
      expect(
        PrescriptionAdjustmentRule.adjustedTarget(
          level: 2,
          blockKind: BlockKind.circuit,
          targetKind: TargetKind.duration,
          base: 21.25,
        ),
        26,
      );
    },
  );

  test('an item keeps sets, rest and tempo; max never drops below min', () {
    const base = ItemSnapshot(
      sortOrder: 1,
      targetKind: TargetKind.reps,
      targetMin: 2,
      targetMax: 2,
      sets: 3,
      restSeconds: 45,
      tempo: '3-1-1',
    );
    final easier = PrescriptionAdjustmentRule.adjustItem(
      level: -2,
      blockKind: BlockKind.straight,
      item: base,
    );
    expect(easier.targetMin, 2);
    expect(easier.targetMax, 2);
    expect(easier.sets, 3);
    expect(easier.restSeconds, 45);
    expect(easier.tempo, '3-1-1');

    const range = ItemSnapshot(
      sortOrder: 1,
      targetKind: TargetKind.reps,
      targetMin: 10,
      targetMax: 12,
      sets: 3,
      restSeconds: 45,
    );
    final harder = PrescriptionAdjustmentRule.adjustItem(
      level: 1,
      blockKind: BlockKind.straight,
      item: range,
    );
    expect((harder.targetMin, harder.targetMax), (12, 14));
    // A null max stays null.
    const open = ItemSnapshot(
      sortOrder: 1,
      targetKind: TargetKind.reps,
      targetMin: 10,
      sets: 1,
      restSeconds: 0,
    );
    expect(
      PrescriptionAdjustmentRule.adjustItem(
        level: 1,
        blockKind: BlockKind.circuit,
        item: open,
      ).targetMax,
      isNull,
    );
  });

  test('the snapshot object matches the runtime contract\'s shape', () {
    const prescription = PrescriptionSnapshot(
      snapshotVersion: 2,
      block: BlockSnapshot(
        sortOrder: 2,
        kind: BlockKind.straight,
        rounds: 1,
        restBetweenRoundsSeconds: 0,
      ),
      item: ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 10,
        targetMax: 12,
        sets: 3,
        restSeconds: 45,
      ),
    );
    final scaled = PrescriptionAdjustmentRule.adjustPrescription(
      prescription,
      level: 1,
      adjustmentId: 'a5000000-0000-4000-8000-000000000071',
    );
    // rpc-workout-runtime 1.2.0's own example.
    expect(scaled.toJson()['adjustment'], <String, dynamic>{
      'level': 1,
      'rule_version': 1,
      'adjustment_id': 'a5000000-0000-4000-8000-000000000071',
      'applied': true,
      'base_target_min': 10,
      'base_target_max': 12,
    });
    expect(scaled.item.targetMin, 12);
    expect(scaled.item.targetMax, 14);

    const warmup = PrescriptionSnapshot(
      snapshotVersion: 2,
      block: BlockSnapshot(
        sortOrder: 1,
        kind: BlockKind.warmup,
        rounds: 1,
        restBetweenRoundsSeconds: 0,
      ),
      item: ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.duration,
        targetMin: 60,
        sets: 1,
        restSeconds: 0,
      ),
    );
    final exempt = PrescriptionAdjustmentRule.adjustPrescription(
      warmup,
      level: -2,
    );
    expect(exempt.item.targetMin, 60);
    expect(exempt.adjustment!.applied, isFalse);
    expect(exempt.adjustment!.exempt, 'warmup');
    // Level 0 adds nothing: the row stays byte-identical to version 1's.
    expect(
      PrescriptionAdjustmentRule.adjustPrescription(
        prescription,
        level: 0,
      ).toJson().containsKey('adjustment'),
      isFalse,
    );
  });
}
