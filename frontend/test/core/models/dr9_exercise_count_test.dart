import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR9 (D-060 Q7): the exercise count a user reads covers the main part of
/// a workout only, on the free-workout listing and on a programme day.
void main() {
  Map<String, dynamic> block(String? kind, int count) => <String, dynamic>{
    'block_kind': ?kind,
    'items': <Map<String, dynamic>>[
      <String, dynamic>{'count': count},
    ],
  };

  // The shape of `core-finisher-3` in content: a warm-up, a three-move
  // circuit and a cool-down (6 items in all).
  final finisher = <Map<String, dynamic>>[
    block('warmup', 2),
    block('circuit', 3),
    block('cooldown', 1),
  ];

  test('preview and card agree across warmup, main and cooldown blocks', () {
    for (final kind in ['straight', 'circuit', 'future_kind', null]) {
      final counts = [block('warmup', 2), block(kind, 3), block('cooldown', 1)];
      final release = WorkoutReleaseView.fromJson({
        'id': 'r',
        'release_number': 1,
        'blocks': [
          for (var b = 0; b < counts.length; b++)
            {
              'id': 'b$b',
              'sort_order': b,
              'block_kind': counts[b]['block_kind'],
              'rounds': 2,
              'rest_between_rounds_seconds': 0,
              'items': [
                for (var i = 0; i < [2, 3, 1][b]; i++)
                  {
                    'id': 'i$b-$i',
                    'sort_order': i,
                    'exercise_release_id': 'e',
                    'target_kind': 'reps',
                    'sets': 2,
                    'rest_seconds': 0,
                  },
              ],
            },
        ],
      });
      expect(release.itemCount, 6);
      expect(release.mainPartItemCount, 3);
      final day = ProgramDayView.fromJson({
        'id': 'd',
        'week_number': 1,
        'day_number': 1,
        'workout_release_id': 'r',
        'workout': {'blocks': counts},
      });
      expect(release.mainPartItemCount, day.workout!.exerciseCount);
      expect(release.mainPartItemCount, mainPartItemCount(counts));
    }
    expect(
      const WorkoutReleaseView(id: 'empty', releaseNumber: 1).mainPartItemCount,
      0,
    );
  });

  group('mainPartItemCount', () {
    test('leaves the warm-up and cool-down out', () {
      expect(mainPartItemCount(finisher), 3);
    });

    test('counts straight, circuit and an unknown future kind', () {
      expect(
        mainPartItemCount(<Map<String, dynamic>>[
          block('straight', 4),
          block('circuit', 2),
          block('superset', 1),
        ]),
        7,
      );
    });

    test('a block read without its kind (an old cache) still counts', () {
      expect(mainPartItemCount(<Map<String, dynamic>>[block(null, 5)]), 5);
    });

    test('null without the embed; zero for an all-warm-up workout', () {
      expect(mainPartItemCount(null), isNull);
      expect(mainPartItemCount(<Map<String, dynamic>>[block('warmup', 1)]), 0);
    });
  });

  test('a listing reads "3 exercises" for a three-move finisher', () {
    final listing = FreeWorkoutListing.fromJson(<String, dynamic>{
      'workout_id': 'w',
      'focus': 'core',
      'difficulty': 'beginner',
      'sort_order': 1,
      'workout': <String, dynamic>{
        'slug': 'core-finisher-3',
        'releases': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r',
            'estimated_duration_seconds': 600,
            'translations': <Map<String, dynamic>>[],
            'blocks': finisher,
          },
        ],
      },
    })!;
    expect(listing.exerciseCount, 3);
  });

  test('a programme day counts its main part and survives the cache', () {
    final day = ProgramDayView.fromJson(<String, dynamic>{
      'id': 'd',
      'week_number': 1,
      'day_number': 1,
      'workout_release_id': 'r',
      'workout': <String, dynamic>{
        'estimated_duration_seconds': 600,
        'translations': <Map<String, dynamic>>[],
        'blocks': finisher,
      },
    });
    expect(day.workout!.exerciseCount, 3);
    expect(ProgramDayView.fromJson(day.toJson()).workout!.exerciseCount, 3);
  });
}
