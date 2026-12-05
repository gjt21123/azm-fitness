import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/catalog/presentation/exercise_workouts.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// SF2b (`data-access.v1.md` 1.2.2) on the mock and the decoders: the day
/// workout summary (DEF-13) and the D-028 read (DEF-08). The server answers
/// these shapes are compared with are in `docs/handoffs/evidence/sf2b/`.
void main() {
  const exerciseInBoth = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
  const exerciseInTwoOnly = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02';

  group('ProgramDayWorkout decoder', () {
    test('sums one count per block and keeps the title and duration', () {
      // The PostgREST shape recorded on the development project.
      final day = ProgramDayView.fromJson(<String, dynamic>{
        'id': '82000000-0000-4000-8000-000000000001',
        'week_number': 1,
        'day_number': 1,
        'workout_release_id': '71000000-0000-4000-8000-000000000001',
        'workout': <String, dynamic>{
          'blocks': <Object>[
            <String, dynamic>{
              'items': <Object>[
                <String, dynamic>{'count': 3},
              ],
            },
            <String, dynamic>{
              'items': <Object>[
                <String, dynamic>{'count': 4},
              ],
            },
            <String, dynamic>{
              'items': <Object>[
                <String, dynamic>{'count': 1},
              ],
            },
          ],
          'translations': <Object>[
            <String, dynamic>{'title': 'الجسم كاملاً أ'},
          ],
          'estimated_duration_seconds': 1020,
        },
      });
      expect(day.workout!.title, 'الجسم كاملاً أ');
      expect(day.workout!.estimatedDurationSeconds, 1020);
      expect(day.workout!.exerciseCount, 8);

      final again = ProgramDayView.fromJson(day.toJson());
      expect(again.workout!.title, 'الجسم كاملاً أ');
      expect(again.workout!.estimatedDurationSeconds, 1020);
      expect(again.workout!.exerciseCount, 8);
    });

    test('a day without the embed (the history read) has no summary', () {
      final day = ProgramDayView.fromJson(<String, dynamic>{
        'id': 'd',
        'week_number': 1,
        'day_number': 2,
        'workout_release_id': 'w',
      });
      expect(day.workout, isNull);
      expect(day.toJson().containsKey('workout'), isFalse);
    });

    test('a missing translation leaves the title null', () {
      final workout = ProgramDayWorkout.maybeFromJson(<String, dynamic>{
        'estimated_duration_seconds': null,
        'translations': <Object>[],
      })!;
      expect(workout.title, isNull);
      expect(workout.estimatedDurationSeconds, isNull);
      expect(workout.exerciseCount, isNull);
    });
  });

  group('mock day summaries (DEF-13)', () {
    test('the catalog read carries each day workout in the locale', () async {
      final backend = MockBackend();
      final en = await backend.fetchPublishedProgramReleases(locale: 'en');
      final first = en.first.days.first.workout!;
      expect(first.title, 'Warm-up start');
      expect(first.estimatedDurationSeconds, 120);
      // D-060 Q7 (DR9): the main part only; this day is all warm-up.
      expect(first.exerciseCount, 0);
      final second = en.first.days[1].workout!;
      expect(second.title, 'Full body basics');
      expect(second.estimatedDurationSeconds, 900);
      expect(second.exerciseCount, 3);

      final ar = await backend.fetchPublishedProgramReleases(locale: 'ar');
      expect(ar.first.days.first.workout!.title, 'بداية الإحماء');
      expect(
        ar.every((release) => release.days.every((d) => d.workout != null)),
        isTrue,
      );
    });

    test('the schedule read carries the same summaries', () async {
      final backend = MockBackend();
      await backend.enrollInProgram(
        clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      final enrollment = (await backend.fetchActiveEnrollment(locale: 'ar'))!;
      final days = enrollment.release.days;
      expect(days.map((d) => d.workout!.title), <String>[
        'بداية الإحماء',
        days[1].workout!.title!,
      ]);
      expect(days.map((d) => d.workout!.exerciseCount), <int>[0, 3]);
      expect(days.map((d) => d.workout!.estimatedDurationSeconds), <int>[
        120,
        900,
      ]);
    });
  });

  group('mock D-028 read (DEF-08)', () {
    test('lists every published workout containing the exercise', () async {
      final backend = MockBackend();
      final rows = await backend.fetchWorkoutsWithExercise(
        locale: 'en',
        exerciseReleaseId: exerciseInBoth,
      );
      final ids = rows.map((row) => row.workoutReleaseId).toList();
      expect(ids, <String>[
        MockBackend.workoutReleaseOneId,
        MockBackend.workoutReleaseTwoId,
        // SF3-A3: every free listing used to borrow release two's blocks
        // verbatim; `dumbbell-upper` now gets a genuinely loaded release
        // instead (so the load stepper has something real to show), which
        // does not contain this bodyweight exercise.
        ...FreeWorkoutFixtures.releaseIds.where(
          (id) => id != FreeWorkoutFixtures.dumbbellUpperReleaseId,
        ),
      ]);
      expect(ids, List<String>.of(ids)..sort(), reason: 'order=id.asc');
      final one = rows.first;
      expect(one.title, 'Warm-up start');
      expect(one.estimatedDurationSeconds, 120);
      expect(one.programReleaseIds, hasLength(2));
      expect(rows.last.programReleaseIds, isEmpty);
    });

    test('an exercise in one programme workout and the free ones', () async {
      final rows = await MockBackend().fetchWorkoutsWithExercise(
        locale: 'ar',
        exerciseReleaseId: exerciseInTwoOnly,
      );
      expect(
        rows.map((row) => row.workoutReleaseId),
        isNot(contains(MockBackend.workoutReleaseOneId)),
      );
      expect(rows.first.workoutReleaseId, MockBackend.workoutReleaseTwoId);
    });

    test('an unknown exercise and a retired free release', () async {
      final backend = MockBackend();
      expect(
        await backend.fetchWorkoutsWithExercise(
          locale: 'en',
          exerciseReleaseId: 'unknown',
        ),
        isEmpty,
      );
      backend.retireFreeWorkoutRelease(FreeWorkoutFixtures.fullBodyAReleaseId);
      final rows = await backend.fetchWorkoutsWithExercise(
        locale: 'en',
        exerciseReleaseId: exerciseInBoth,
      );
      expect(
        rows.map((row) => row.workoutReleaseId),
        isNot(contains(FreeWorkoutFixtures.fullBodyAReleaseId)),
      );
    });

    test('the server row decodes, without repeated programmes', () {
      final row = ExerciseWorkoutView.fromJson(<String, dynamic>{
        'id': '71000000-0000-4000-8000-000000000002',
        'estimated_duration_seconds': 960,
        'blocks': <Object>[],
        'translations': <Object>[
          <String, dynamic>{'title': 'Full body B'},
        ],
        'days': <Object>[
          <String, dynamic>{'program_release_id': 'p1'},
          <String, dynamic>{'program_release_id': 'p2'},
          <String, dynamic>{'program_release_id': 'p2'},
        ],
      });
      expect(row.title, 'Full body B');
      expect(row.estimatedDurationSeconds, 960);
      expect(row.programReleaseIds, <String>['p1', 'p2']);
    });
  });

  group('exerciseWorkoutDestination', () {
    const workout = ExerciseWorkoutView(
      workoutReleaseId: 'w2',
      programReleaseIds: <String>['p9'],
    );
    ProgramSchedule schedule() => ProgramSchedule.build(
      enrollment: const ProgramEnrollmentView(
        id: 'e',
        status: EnrollmentStatus.active,
        startedOn: '2026-10-19',
        release: ProgramReleaseView(
          id: 'p1',
          durationWeeks: 1,
          sessionsPerWeek: 2,
          difficulty: 'beginner',
          days: <ProgramDayView>[
            ProgramDayView(
              id: 'day-a',
              weekNumber: 1,
              dayNumber: 1,
              workoutReleaseId: 'w2',
            ),
            ProgramDayView(
              id: 'day-b',
              weekNumber: 1,
              dayNumber: 4,
              workoutReleaseId: 'w2',
            ),
          ],
        ),
      ),
      sessions: const [],
      today: DateTime(2026, 10, 22),
    );
    FreeWorkoutListing listing({String? entitlement}) =>
        FreeWorkoutListing.fromJson(<String, dynamic>{
          ...FreeWorkoutFixtures.listingRows('en').first,
          'entitlement': entitlement == null
              ? null
              : <String, dynamic>{'key': entitlement},
          'workout': <String, dynamic>{
            'slug': 'x',
            'releases': <Object>[
              <String, dynamic>{
                'id': 'w2',
                'estimated_duration_seconds': 600,
                'translations': <Object>[
                  <String, dynamic>{'title': 'W2'},
                ],
              },
            ],
          },
        })!;

    test('a day of the active schedule opens its programme-day preview', () {
      final (kind, location) = exerciseWorkoutDestination(
        workout,
        schedule: schedule(),
        listings: <FreeWorkoutListing>[listing()],
      );
      expect(kind, ExerciseWorkoutKind.yourProgram);
      expect(location, '/workout?day=day-a');
    });

    test('a free listing opens the free preview, a Premium one Discover', () {
      expect(
        exerciseWorkoutDestination(
          workout,
          listings: <FreeWorkoutListing>[listing()],
        ),
        (ExerciseWorkoutKind.free, '/workout?release=w2'),
      );
      final (kind, location) = exerciseWorkoutDestination(
        workout,
        listings: <FreeWorkoutListing>[listing(entitlement: 'premium')],
      );
      expect(kind, ExerciseWorkoutKind.freePremium);
      expect(location, isNot(contains('release=')));
    });

    test('otherwise the first scheduling programme, else nothing', () {
      expect(exerciseWorkoutDestination(workout), (
        ExerciseWorkoutKind.program,
        '/programs/p9',
      ));
      expect(
        exerciseWorkoutDestination(
          const ExerciseWorkoutView(workoutReleaseId: 'w3'),
        ),
        (ExerciseWorkoutKind.none, null),
      );
    });
  });
}
