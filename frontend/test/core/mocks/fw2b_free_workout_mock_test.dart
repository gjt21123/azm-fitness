import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// FW2b: the frontend half of data-access 1.1.0 and metrics 1.1.0 (RFC-0003)
/// on the mock — the Discover listing, nullable enrolment/day in the
/// whole-history read with its `workout_release` embed, and the M2 streak.
void main() {
  group('decoders (data-access 1.1.0)', () {
    test('a listing row decodes free, Premium and an unknown focus', () {
      final free = FreeWorkoutListing.fromJson(
        FreeWorkoutFixtures.listingRows('en').first,
      )!;
      expect(free.focus, WorkoutFocus.fullBody);
      expect(free.difficulty, ExerciseDifficulty.beginner);
      expect(free.slug, 'full-body-a');
      expect(free.title, 'Full body A');
      expect(free.minutes, 17);
      expect(free.isPremium, isFalse);

      final premium = FreeWorkoutListing.fromJson(<String, dynamic>{
        ...FreeWorkoutFixtures.listingRows('ar')[2],
        'focus': 'chest',
      })!;
      expect(premium.entitlementKey, 'premium');
      expect(premium.isPremium, isTrue);
      expect(premium.focus, WorkoutFocus.unknown);
      expect(premium.title, 'دائرة الجسم كاملاً');
    });

    test('a row whose workout has no published release is dropped', () {
      final row = <String, dynamic>{
        ...FreeWorkoutFixtures.listingRows('en').first,
        'workout': <String, dynamic>{'slug': 'x', 'releases': <Object>[]},
      };
      expect(FreeWorkoutListing.fromJson(row), isNull);
    });

    test('a free and a programme history row both decode', () {
      // The FW1 PostgREST shape (`docs/handoffs/evidence/fw1`): a free row
      // carries null enrolment, day and `day` embed.
      final free = WorkoutSessionSummary.fromJson(<String, dynamic>{
        'id': 's-free',
        'client_session_id': 'c-free',
        'enrollment_id': null,
        'program_day_id': null,
        'status': 'completed',
        'started_at': '2026-10-21T08:00:00+00:00',
        'finished_at': '2026-10-21T08:20:00+00:00',
        'finished_local_date': '2026-10-21',
        'day': null,
        'workout_release': <String, dynamic>{
          'id': 'r1',
          'translations': <Map<String, dynamic>>[
            <String, dynamic>{'locale': 'ar', 'title': 'الجسم كاملاً أ'},
            <String, dynamic>{'locale': 'en', 'title': 'Full body A'},
          ],
        },
      });
      expect(free.isFree, isTrue);
      expect(free.planDayId, isNull);
      expect(free.enrollmentId, isNull);
      expect(free.day, isNull);
      expect(free.workoutRelease!.titleFor('en'), 'Full body A');
      expect(free.workoutRelease!.titleFor('ar'), 'الجسم كاملاً أ');

      final programme = WorkoutSessionSummary.fromJson(<String, dynamic>{
        'id': 's-prog',
        'client_session_id': 'c-prog',
        'enrollment_id': 'e1',
        'program_day_id': 'd1',
        'status': 'completed',
        'started_at': '2026-10-20T08:00:00+00:00',
        'finished_at': '2026-10-20T08:20:00+00:00',
        'finished_local_date': '2026-10-20',
        'day': <String, dynamic>{
          'id': 'd1',
          'week_number': 1,
          'day_number': 1,
          'workout_release_id': 'r1',
        },
        'workout_release': <String, dynamic>{
          'id': 'r1',
          'translations': <Object>[],
        },
      });
      expect(programme.isFree, isFalse);
      expect(programme.planDayId, 'd1');
      expect(programme.day!.dayNumber, 1);
      expect(programme.workoutRelease!.titleFor('en'), isNull);

      // A pre-1.1.0 row (no embed) still decodes.
      final old = WorkoutSessionSummary.fromJson(<String, dynamic>{
        'id': 's',
        'client_session_id': 'c',
        'program_day_id': 'd1',
        'status': 'active',
        'started_at': '2026-10-20T08:00:00+00:00',
      });
      expect(old.workoutRelease, isNull);
      expect(old.isFree, isFalse);
    });
  });

  group('mock listing', () {
    test('11 rows in focus, level, position order; six Premium', () async {
      final rows = await MockBackend().fetchFreeWorkoutListings(locale: 'en');
      expect(rows, hasLength(11));
      expect(rows.where((row) => row.isPremium), hasLength(6));
      final order = <String>[
        for (final row in rows)
          '${row.focus.index}.${row.difficulty.index}.${row.sortOrder}',
      ];
      final sorted = <String>[...order]..sort();
      expect(order, sorted);
      expect(rows.first.slug, 'full-body-a');
    });

    test('a listed release opens in the preview read', () async {
      final release = await MockBackend().fetchWorkoutRelease(
        locale: 'ar',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      );
      expect(release!.translations.single.title, 'الجسم كاملاً أ');
      expect(release.estimatedDurationSeconds, 1020);
      expect(release.blocks, isNotEmpty);
    });
  });

  group('free sessions in history and metrics (metrics 1.1.0)', () {
    final now = DateTime.utc(2026, 10, 21, 9);
    late MockBackend backend;

    setUp(() => backend = MockBackend(clock: () => now));

    // A completed free session through the mock's own `start_free_workout`
    // and `complete_workout` (FW2a removed the FW2b seed seam).
    var seeded = 0;
    Future<void> seedFreeDaysAgo(int days) async {
      final finished = now.subtract(Duration(days: days));
      final clientSessionId = 'free-seed-${seeded++}';
      await backend.startFreeWorkout(
        clientSessionId: clientSessionId,
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: finished.subtract(const Duration(minutes: 20)),
      );
      await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: finished,
        activeDurationSeconds: 900,
      );
    }

    test('history labels a free row with both titles and no day', () async {
      await seedFreeDaysAgo(0);
      final history = await backend.fetchSessionHistory();
      final row = history.single;
      expect(row.isFree, isTrue);
      expect(row.day, isNull);
      expect(row.finishedLocalDate, '2026-10-21');
      expect(row.workoutRelease!.titleFor('en'), 'Full body A');
      expect(row.workoutRelease!.titleFor('ar'), 'الجسم كاملاً أ');
    });

    test('totals and the weekly goal count it; programme progress does '
        'not', () async {
      await seedFreeDaysAgo(0);
      final totals = await backend.fetchMetricsTotals();
      expect(totals.sessionsCompleted, 1);
      expect(totals.activeDurationSeconds, 900);
      final goal = await backend.fetchMetricsWeeklyGoal();
      expect(goal!.completedDaysThisWeek, 1);
      expect(await backend.fetchMetricsProgramProgress(), isEmpty);
      expect((await backend.fetchCurrentStreak()).completedToday, isTrue);
    });

    // The metrics contract's M2 example rows (`T-170`).
    test('M2: free only, the last one 3 days ago keeps the run', () async {
      await seedFreeDaysAgo(3);
      expect((await backend.fetchCurrentStreak()).streakDays, 1);
    });

    test('M2: free only, the last one 4 days ago reads 0', () async {
      await seedFreeDaysAgo(4);
      expect((await backend.fetchCurrentStreak()).streakDays, 0);
    });

    test('M2: two rest days between free sessions continue the run', () async {
      await seedFreeDaysAgo(9);
      await seedFreeDaysAgo(6);
      await seedFreeDaysAgo(3);
      await seedFreeDaysAgo(0);
      expect((await backend.fetchCurrentStreak()).streakDays, 4);
    });

    test('M2: a three-day gap breaks it; later days count again', () async {
      await seedFreeDaysAgo(8);
      await seedFreeDaysAgo(4);
      await seedFreeDaysAgo(2);
      expect((await backend.fetchCurrentStreak()).streakDays, 2);
    });
  });
}
