import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// CW1b (RFC-0008, data-access 1.6.0, rpc-custom-workout 1.0.0,
/// rpc-workout-runtime 1.4.0): the hand-written decoders, the area rule, the
/// limits and the custom snapshot against the shared vectors.
void main() {
  Map<String, dynamic> libraryRow({
    List<Map<String, dynamic>> muscles = const <Map<String, dynamic>>[],
    List<Map<String, dynamic>>? releases,
  }) => <String, dynamic>{
    'exercise_id': '60000000-0000-4000-8000-000000000099',
    'library_kind': 'warmup',
    'default_target_kind': 'duration',
    'default_target': 30,
    'recommended_rank': null,
    'exercise': <String, dynamic>{
      'slug': 'example',
      'releases':
          releases ??
          <Map<String, dynamic>>[
            // The contract's embed: no `exercise_id`, `release_number` or
            // `exercise` on the release (CW1b-C01).
            <String, dynamic>{
              'id': '61000000-0000-4000-8000-000000000099',
              'difficulty': 'beginner',
              'translations': <Map<String, dynamic>>[
                <String, dynamic>{'name': 'Example', 'summary': null},
              ],
              'muscles': muscles,
              'equipment': <Map<String, dynamic>>[
                <String, dynamic>{
                  'requirement': 'optional',
                  'equipment': <String, dynamic>{'code': 'mat'},
                },
              ],
              'media': const <Map<String, dynamic>>[],
            },
          ],
    },
  };

  Map<String, dynamic> muscle(
    String code,
    String role,
    int sortOrder,
  ) => <String, dynamic>{
    'role': role,
    'muscle_group': <String, dynamic>{'code': code, 'sort_order': sortOrder},
  };

  group('library row', () {
    test('decodes the contract shape, filling the release from its parent', () {
      final entry = CustomLibraryEntry.fromJson(
        libraryRow(
          muscles: <Map<String, dynamic>>[muscle('core', 'primary', 6)],
        ),
      )!;
      expect(entry.exerciseId, '60000000-0000-4000-8000-000000000099');
      expect(entry.kind, CustomLibraryKind.warmup);
      expect(entry.defaultTargetKind, TargetKind.duration);
      expect(entry.defaultTarget, 30);
      expect(entry.recommendedRank, isNull);
      expect(entry.release.id, '61000000-0000-4000-8000-000000000099');
      expect(entry.release.exerciseId, entry.exerciseId);
      expect(entry.slug, 'example');
      expect(entry.release.displayName, 'Example');
      expect(entry.area, CustomArea.abs);
      expect(entry.isEquipmentFree, isTrue, reason: 'a mat is optional');
    });

    test('no published release in the embed drops the row', () {
      expect(
        CustomLibraryEntry.fromJson(
          libraryRow(releases: const <Map<String, dynamic>>[]),
        ),
        isNull,
      );
    });

    test('the area is the first primary muscle by sort order', () {
      final entry = CustomLibraryEntry.fromJson(
        libraryRow(
          muscles: <Map<String, dynamic>>[
            muscle('quadriceps', 'primary', 8),
            muscle('chest', 'secondary', 1),
            muscle('glutes', 'primary', 7),
          ],
        ),
      )!;
      expect(entry.area, CustomArea.glutes);
    });

    test('the data-access table, RFC-0001 codes included; full body and '
        'unknown codes have no area', () {
      const table = <String, CustomArea?>{
        'core': CustomArea.abs,
        'obliques': CustomArea.abs,
        'chest': CustomArea.chest,
        'biceps': CustomArea.arm,
        'triceps': CustomArea.arm,
        'back': CustomArea.back,
        'lats': CustomArea.back,
        'upper_back': CustomArea.back,
        'lower_back': CustomArea.back,
        'shoulders': CustomArea.shoulder,
        'quadriceps': CustomArea.legs,
        'hamstrings': CustomArea.legs,
        'calves': CustomArea.legs,
        'adductors': CustomArea.legs,
        'hip_flexors': CustomArea.legs,
        'glutes': CustomArea.glutes,
        'glute_medius': CustomArea.glutes,
        'full_body': null,
        'neck': null,
      };
      for (final entry in table.entries) {
        expect(CustomArea.ofMuscle(entry.key), entry.value, reason: entry.key);
      }
    });

    test('an unknown library kind decodes as unknown', () {
      final row = libraryRow()..['library_kind'] = 'mobility';
      expect(CustomLibraryEntry.fromJson(row)!.kind, CustomLibraryKind.unknown);
    });

    test('the device cache keeps every field, the area included', () {
      final entry = CustomLibraryEntry.fromJson(
        libraryRow(
          muscles: <Map<String, dynamic>>[muscle('chest', 'primary', 1)],
        ),
      )!;
      final back = CustomLibraryEntry.fromCache(
        jsonDecode(jsonEncode(entry.toCache())) as Map<String, dynamic>,
      );
      expect(back.exerciseId, entry.exerciseId);
      expect(back.kind, entry.kind);
      expect(back.defaultTargetKind, entry.defaultTargetKind);
      expect(back.defaultTarget, entry.defaultTarget);
      expect(back.area, CustomArea.chest);
      expect(back.release.id, entry.release.id);
      expect(back.release.displayName, 'Example');
    });

    test('defaultFor: the default for its kind, 10 reps or 20 s otherwise', () {
      final entry = CustomLibraryEntry.fromJson(libraryRow())!;
      expect(entry.defaultFor(TargetKind.duration), 30);
      expect(entry.defaultFor(TargetKind.reps), 10);
    });

    test('the mock library is the 29 entries, ranked first, no kettlebell '
        'swing', () {
      final entries = CustomWorkoutFixtures.rows('en')
          .map(CustomLibraryEntry.fromJson)
          .whereType<CustomLibraryEntry>()
          .toList();
      expect(entries, hasLength(29));
      expect(entries.map((e) => e.slug), isNot(contains('kettlebell-swing')));
      final ranks = entries.map((e) => e.recommendedRank).toList();
      expect(ranks.take(6), <int>[1, 2, 3, 4, 5, 6]);
      expect(ranks.skip(6).every((rank) => rank == null), isTrue);
      final ids = entries.skip(6).map((e) => e.exerciseId).toList();
      expect(ids, <String>[...ids]..sort());
      expect(
        entries
            .where((e) => e.kind == CustomLibraryKind.warmup)
            .map((e) => e.slug),
        unorderedEquals(<String>['jumping-jack', 'high-knees']),
      );
      final jumpingJack = entries.firstWhere((e) => e.slug == 'jumping-jack');
      expect(jumpingJack.area, isNull, reason: 'full body has no tile');
      final squat = entries.firstWhere((e) => e.slug == 'bodyweight-squat');
      expect(squat.area, CustomArea.legs);
      expect(squat.release.displayName, 'Bodyweight squat');
    });
  });

  group('definitions', () {
    test('decodes the owner read and the save response', () {
      final read = CustomWorkout.fromJson(<String, dynamic>{
        'id': '466da4ad-0000-4000-8000-000000000001',
        'name': 'تمريني الصباحي',
        'rest_seconds': 20,
        'revision': 2,
        'updated_at': '2026-10-29T11:48:48.655432+00:00',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'sort_order': 2,
            'exercise_id': '60000000-0000-4000-8000-000000000011',
            'target_kind': 'duration',
            'target_value': 45,
          },
          <String, dynamic>{
            'sort_order': 1,
            'exercise_id': '60000000-0000-4000-8000-000000000004',
            'target_kind': 'reps',
            'target_value': 12,
          },
        ],
      });
      expect(read.id, '466da4ad-0000-4000-8000-000000000001');
      expect(read.revision, 2);
      expect(read.replayed, isFalse);
      expect(read.items.map((i) => i.sortOrder), <int>[1, 2]);
      expect(read.items.first.targetKind, TargetKind.reps);

      final saved = CustomWorkout.fromJson(<String, dynamic>{
        'custom_workout_id': '466da4ad-0000-4000-8000-000000000001',
        'revision': 1,
        'name': 'x',
        'rest_seconds': 0,
        'items': const <Map<String, dynamic>>[],
        'updated_at': '2026-10-29T11:48:48Z',
        'replayed': true,
      });
      expect(saved.id, '466da4ad-0000-4000-8000-000000000001');
      expect(saved.replayed, isTrue);

      final back = CustomWorkout.fromJson(read.toJson());
      expect(back.items.length, 2);
      expect(back.updatedAt, read.updatedAt);
    });

    test('the save payload names exercise ids with reps or seconds', () {
      const item = CustomWorkoutItem(
        sortOrder: 1,
        exerciseId: 'e',
        targetKind: TargetKind.duration,
        targetValue: 20,
      );
      expect(item.toSaveJson(), <String, dynamic>{
        'exercise_id': 'e',
        'target_kind': 'duration',
        'target_value': 20,
      });
      expect(
        const CustomWorkoutStartItem(
          exerciseReleaseId: 'r',
          targetKind: TargetKind.reps,
          targetValue: 8,
        ).toJson(),
        <String, dynamic>{
          'exercise_release_id': 'r',
          'target_kind': 'reps',
          'target_value': 8,
        },
      );
    });
  });

  group('limits', () {
    test('names: trimmed, 1–50 characters, no control characters', () {
      expect(CustomWorkoutLimits.normalizedName('  Legs  '), 'Legs');
      expect(CustomWorkoutLimits.normalizedName('   '), isNull);
      expect(CustomWorkoutLimits.normalizedName('a' * 50), 'a' * 50);
      expect(CustomWorkoutLimits.normalizedName('a' * 51), isNull);
      expect(CustomWorkoutLimits.normalizedName('a\tb'), isNull);
      expect(CustomWorkoutLimits.normalizedName('تمريني ١'), 'تمريني ١');
    });

    test('targets: reps 1–100, seconds 5–600, nothing else', () {
      expect(CustomWorkoutLimits.targetInRange(TargetKind.reps, 0), isFalse);
      expect(CustomWorkoutLimits.targetInRange(TargetKind.reps, 1), isTrue);
      expect(CustomWorkoutLimits.targetInRange(TargetKind.reps, 100), isTrue);
      expect(CustomWorkoutLimits.targetInRange(TargetKind.reps, 101), isFalse);
      expect(
        CustomWorkoutLimits.targetInRange(TargetKind.duration, 4),
        isFalse,
      );
      expect(CustomWorkoutLimits.targetInRange(TargetKind.duration, 5), isTrue);
      expect(
        CustomWorkoutLimits.targetInRange(TargetKind.duration, 600),
        isTrue,
      );
      expect(
        CustomWorkoutLimits.targetInRange(TargetKind.duration, 601),
        isFalse,
      );
      expect(
        CustomWorkoutLimits.targetInRange(TargetKind.distance, 10),
        isFalse,
      );
    });

    test('the estimate: 3 s a rep or the seconds, then rest and 10 s per '
        'change', () {
      expect(estimateCustomWorkoutSeconds(const <(TargetKind, int)>[], 20), 0);
      expect(
        estimateCustomWorkoutSeconds(<(TargetKind, int)>[
          (TargetKind.reps, 10),
        ], 20),
        30,
      );
      expect(
        estimateCustomWorkoutSeconds(<(TargetKind, int)>[
          (TargetKind.reps, 10),
          (TargetKind.duration, 20),
          (TargetKind.duration, 30),
        ], 20),
        30 + 20 + 30 + 2 * (20 + 10),
      );
    });
  });

  group('custom snapshot vectors (custom-snapshot-vectors.v1.json 1.0.0)', () {
    final vectors = jsonDecode(
      File('../contracts/backend/custom-snapshot-vectors.v1.json')
          .readAsStringSync(),
    ) as Map<String, dynamic>;

    test('is the version this build reads', () {
      expect(vectors['version'], '1.0.0');
      expect(vectors['cases'], hasLength(3));
    });

    for (final raw in (vectors['cases'] as List<dynamic>)) {
      final vector = raw as Map<String, dynamic>;
      test('${vector['name']}: the client builds the server snapshot', () {
        final rest = vector['rest_seconds'] as int;
        final items = (vector['items'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        final expected = (vector['expected'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        expect(items, hasLength(expected.length));
        for (final (index, item) in items.indexed) {
          final prescription = customSnapshotPrescription(
            sortOrder: index + 1,
            targetKind: customTargetKindFromWire(item['target_kind']),
            targetValue: item['target_value'] as int,
            restSeconds: rest,
          );
          expect(expected[index]['sort_order'], index + 1);
          expect(expected[index]['workout_item_id'], isNull);
          expect(prescription, expected[index]['prescription']);
          // RFC-0008 compatibility: the 1.x decoder tolerates `origin`.
          final decoded = PrescriptionSnapshot.fromJson(prescription);
          expect(decoded.snapshotVersion, 1);
          expect(decoded.block.kind, BlockKind.straight);
          expect(decoded.item.targetMin, item['target_value']);
          expect(decoded.item.sets, 1);
          expect(decoded.item.restSeconds, rest);
          expect(decoded.adjustment, isNull);
        }
      });
    }
  });

  test('a start response with a custom session decodes with null release '
      'and item ids', () {
    final result = StartWorkoutResult.fromJson(<String, dynamic>{
      'session_id': 's',
      'client_session_id': 'c',
      'enrollment_id': null,
      'program_day_id': null,
      'workout_release_id': null,
      'custom_workout_id': '466da4ad-0000-4000-8000-000000000001',
      'custom_title': 'تمريني الصباحي',
      'status': 'active',
      'started_at': '2026-10-29T11:18:55.616+00:00',
      'created': true,
      'exercises': <Map<String, dynamic>>[
        <String, dynamic>{
          'session_exercise_id': 'se',
          'sort_order': 1,
          'workout_item_id': null,
          'prescribed_exercise_release_id': 'r',
          'exercise_release_id': 'r',
          'substitution_reason': null,
          'prescription': customSnapshotPrescription(
            sortOrder: 1,
            targetKind: TargetKind.duration,
            targetValue: 20,
            restSeconds: 20,
          ),
        },
      ],
    });
    expect(result.workoutReleaseId, isNull);
    expect(result.customTitle, 'تمريني الصباحي');
    expect(result.customWorkoutId, '466da4ad-0000-4000-8000-000000000001');
    expect(result.exercises.single.workoutItemId, isNull);

    final summary = WorkoutSessionSummary.fromJson(<String, dynamic>{
      'id': 's',
      'client_session_id': 'c',
      'program_day_id': null,
      'status': 'completed',
      'started_at': '2026-10-29T11:18:55Z',
      'custom_workout_id': null,
      'custom_title': 'تمريني الصباحي',
      'workout_release': null,
    });
    expect(summary.isCustom, isTrue);
    expect(summary.workoutRelease, isNull);
    expect(summary.customWorkoutId, isNull);
  });

  test('a catalog row is never mistaken for a custom one', () {
    expect(ExerciseDifficulty.filterable, hasLength(3));
    final summary = WorkoutSessionSummary.fromJson(<String, dynamic>{
      'id': 's',
      'client_session_id': 'c',
      'program_day_id': null,
      'status': 'completed',
      'started_at': '2026-10-29T11:18:55Z',
    });
    expect(summary.isCustom, isFalse);
  });
}
