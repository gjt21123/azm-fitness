import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:flutter_test/flutter_test.dart';

/// The S13 read shapes cannot run against a project in this session, so what
/// can be pinned is pinned: the two S12 lessons that made the catalog query
/// unexecutable for eight sessions. S15 runs the queries themselves.
void main() {
  test('the workout release embed names the exercises foreign key', () {
    // S12 lesson 1: `exercises` is reachable from `exercise_releases` twice.
    expect(
      SupabaseBackend.workoutReleaseSelect,
      contains('exercises!exercise_releases_exercise_id_fkey(slug)'),
    );
    expect(
      SupabaseBackend.workoutReleaseSelect,
      isNot(contains(RegExp(r'[^!]exercises\(slug\)'))),
    );
  });

  test('the workout release select carries every column the plan needs', () {
    for (final column in <String>[
      'block_kind',
      'rounds',
      'rest_between_rounds_seconds',
      'target_kind',
      'target_min',
      'target_max',
      'sets',
      'rest_seconds',
      'tempo',
      'estimated_duration_seconds',
    ]) {
      expect(SupabaseBackend.workoutReleaseSelect, contains(column));
    }
    expect(
      SupabaseBackend.workoutReleaseSelect,
      contains('storage_provider,object_path,placeholder_key,media_kind'),
    );
  });

  test('the program list shape equals the enrollment release embed', () {
    // One model (`ProgramReleaseView`) serves both reads.
    final embedded = SupabaseBackend.activeEnrollmentSelect
        .split('release:program_releases(')
        .last;
    for (final column in <String>[
      // `status` since S15: a retired pinned release is announced (S14-D06).
      'id,status,duration_weeks,sessions_per_week,difficulty',
      'translations:program_translations(title,description)',
      'days:program_days(id,week_number,day_number,workout_release_id,'
          'workout:workout_releases!program_days_workout_release_id_fkey(',
    ]) {
      expect(SupabaseBackend.programReleaseSelect, contains(column));
      expect(embedded, contains(column));
    }
  });
}
