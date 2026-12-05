import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// BEP1c: the shapes data-access 1.5.0 and metrics 1.2.0 answer, decoded as
/// the contract's examples show them (synthetic ids).
void main() {
  test('a listing row with area and the item-count embed', () {
    final listing = FreeWorkoutListing.fromJson(<String, dynamic>{
      'workout_id': 'f1000000-0000-4000-8000-000000000001',
      'focus': 'core',
      'difficulty': 'beginner',
      'sort_order': 1,
      'area': 'abs',
      'entitlement': null,
      'workout': <String, dynamic>{
        'slug': 'abs-beginner',
        'releases': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'f2000000-0000-4000-8000-000000000001',
            'estimated_duration_seconds': 600,
            'translations': <Map<String, dynamic>>[
              <String, dynamic>{'locale': 'en', 'title': 'Abs beginner'},
            ],
            'blocks': <Map<String, dynamic>>[
              <String, dynamic>{
                'items': <Map<String, dynamic>>[
                  <String, dynamic>{'count': 4},
                ],
              },
              <String, dynamic>{
                'items': <Map<String, dynamic>>[
                  <String, dynamic>{'count': 6},
                ],
              },
            ],
          },
        ],
      },
    })!;
    expect(listing.area, WorkoutArea.abs);
    expect(listing.exerciseCount, 10);
  });

  test('a 1.4.0 listing row (no area, no count) still decodes', () {
    final listing = FreeWorkoutListing.fromJson(<String, dynamic>{
      'workout_id': 'w',
      'focus': 'core',
      'difficulty': 'beginner',
      'sort_order': 1,
      'workout': <String, dynamic>{
        'slug': 'core-foundations',
        'releases': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r',
            'estimated_duration_seconds': 600,
            'translations': <Map<String, dynamic>>[],
          },
        ],
      },
    })!;
    expect(listing.area, isNull);
    expect(listing.exerciseCount, isNull);
  });

  test('the history row names active seconds and the release workout', () {
    final session = WorkoutSessionSummary.fromJson(<String, dynamic>{
      'id': 's',
      'client_session_id': 'c',
      'enrollment_id': null,
      'program_day_id': null,
      'status': 'completed',
      'started_at': '2026-10-23T17:40:00Z',
      'finished_at': '2026-10-23T18:02:00Z',
      'finished_local_date': '2026-10-23',
      'active_duration_seconds': 1140,
      'day': null,
      'workout_release': <String, dynamic>{
        'id': 'r',
        'workout_id': 'w',
        'translations': <Map<String, dynamic>>[],
      },
    });
    expect(session.activeDurationSeconds, 1140);
    expect(session.workoutRelease!.workoutId, 'w');
  });

  test('the profile reads week_starts_on', () {
    final profile = Profile.fromJson(<String, dynamic>{
      'user_id': 'u',
      'locale': 'ar',
      'timezone': 'Asia/Riyadh',
      'unit_system': 'metric',
      'week_starts_on': 6,
    });
    expect(profile.weekStartsOn, DateTime.saturday);
  });

  test('the contract fixture row and the best-streak answer', () {
    final row = BodyMeasurementRow.fromJson(<String, dynamic>{
      'id': 'd1000000-0000-4000-8000-000000000001',
      'local_date': '2026-10-24',
      'measured_at': '2026-10-23T23:12:09+00:00',
      'weight_kg': 72.5,
      'height_m': 1.78,
    });
    expect(row.localDate, DateTime(2026, 10, 24));
    expect(row.measuredAt, DateTime.utc(2026, 10, 23, 23, 12, 9));
    expect(row.weightKg, 72.5);
    expect(row.heightM, 1.78);

    final best = BestStreak.fromJson(<String, dynamic>{
      'best_streak_days': 1,
      'best_ended_on': '2026-10-24',
      'current_streak_days': 1,
      'as_of_date': '2026-10-24',
    });
    expect(best.bestStreakDays, 1);
    expect(best.bestEndedOn, '2026-10-24');
  });
}
