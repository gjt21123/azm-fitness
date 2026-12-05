import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// FB2a's frontend review of FB1's contracts (rpc-workout-runtime 1.2.0,
/// `prescription-adjustment-vectors.v1.json` 1.0.0): the snapshot decoder
/// accepts versions 1 and 2, a missing `adjustment` means level 0, and the
/// shared vectors are reproducible with the integer arithmetic the fixture
/// states. FB2b's preview builds on the same rule.
void main() {
  group('prescription snapshot', () {
    Map<String, dynamic> row({required int version, Object? adjustment}) =>
        <String, dynamic>{
          'snapshot_version': version,
          'block': <String, dynamic>{
            'sort_order': 2,
            'kind': 'straight',
            'rounds': 1,
            'rest_between_rounds_seconds': 0,
          },
          'item': <String, dynamic>{
            'sort_order': 1,
            'target_kind': 'reps',
            'target_min': 12,
            'target_max': 14,
            'sets': 3,
            'rest_seconds': 45,
            'tempo': null,
          },
          'adjustment': ?adjustment,
        };

    test('version 1 still decodes', () {
      final snapshot = PrescriptionSnapshot.fromJson(row(version: 1));
      expect(snapshot.snapshotVersion, 1);
      expect(snapshot.item.targetMin, 12);
    });

    test('version 2 at level 0 has no adjustment and decodes', () {
      final snapshot = PrescriptionSnapshot.fromJson(row(version: 2));
      expect(snapshot.snapshotVersion, 2);
      expect(snapshot.item.targetMax, 14);
    });

    test('version 2 with an adjustment keeps the effective targets', () {
      // The runtime contract's own example: level +1, base 10–12.
      final snapshot = PrescriptionSnapshot.fromJson(
        row(
          version: 2,
          adjustment: <String, dynamic>{
            'level': 1,
            'rule_version': 1,
            'adjustment_id': 'a5000000-0000-4000-8000-000000000071',
            'applied': true,
            'base_target_min': 10.00,
            'base_target_max': 12.00,
          },
        ),
      );
      expect(snapshot.snapshotVersion, 2);
      expect(snapshot.item.targetMin, 12);
      expect(snapshot.item.targetMax, 14);
    });
  });

  group('prescription-adjustment-vectors.v1.json', () {
    final fixture = jsonDecode(
      File('../contracts/backend/prescription-adjustment-vectors.v1.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;
    final factors = fixture['factors_permille'] as Map<String, dynamic>;

    /// The fixture's rule, in integer arithmetic only.
    int adjusted(String blockKind, String targetKind, int level, int base) {
      if (blockKind == 'warmup' || blockKind == 'cooldown') return base;
      if (targetKind == 'distance') return base;
      final factor =
          (factors['$level'] as Map<String, dynamic>)[targetKind == 'reps'
                  ? 'reps'
                  : 'duration']
              as int;
      final scaled = (base * factor + 500) ~/ 1000;
      final int floor;
      final int cap;
      if (targetKind == 'reps') {
        floor = base < 3 ? base : 3;
        cap = base > 50 ? base : 50;
      } else {
        floor = base < 10 ? base : 10;
        final limit = base + 15 < 60 ? base + 15 : 60;
        cap = base > limit ? base : limit;
      }
      return scaled.clamp(floor, cap);
    }

    test('is version 1.0.0 of rule version 1 with 45 unique cases', () {
      expect(fixture['version'], '1.0.0');
      expect(fixture['rule_version'], 1);
      final cases = fixture['cases'] as List<dynamic>;
      expect(cases, hasLength(45));
      expect(
        cases.map((c) => (c as Map<String, dynamic>)['id']).toSet(),
        hasLength(45),
      );
    });

    test('every case is reproduced on the device', () {
      for (final raw in fixture['cases'] as List<dynamic>) {
        final c = raw as Map<String, dynamic>;
        expect(
          adjusted(
            c['block_kind'] as String,
            c['target_kind'] as String,
            c['level'] as int,
            c['base'] as int,
          ),
          c['expected'],
          reason: c['id'] as String,
        );
      }
    });
  });
}
