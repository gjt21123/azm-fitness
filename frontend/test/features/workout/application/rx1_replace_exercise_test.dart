import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/data/workout_edits_store.dart';
import 'package:azm_app/features/workout/data/workout_replacements_store.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';
import '../../../support/workout_test_harness.dart';

/// The mock backend, recording what each start and set-log call sent.
class _RecordingBackend extends MockBackend {
  _RecordingBackend({super.clock});

  final List<List<WorkoutSubstitution>> starts = <List<WorkoutSubstitution>>[];
  final List<SetLogInput> sets = <SetLogInput>[];

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    starts.add(substitutions);
    return super.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      startedAt: startedAt,
      substitutions: substitutions,
    );
  }

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) {
    this.sets.addAll(sets);
    return super.recordSetLogs(clientSessionId: clientSessionId, sets: sets);
  }
}

/// RX1: a replaced exercise is kept on the device per enrolment and
/// workout, played by the player, recorded in the local session, and never
/// sent: the server snapshot keeps the planned exercise and the set logs
/// carry what was done under the item's `session_exercise_id`.
void main() {
  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const pushUpItem = 'c1000000-0000-4000-8000-000000000042';
  const squatRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';

  final wallSit = Rx1Catalog.rows().firstWhere(
    (e) => e.id == Rx1Catalog.wallSit,
  );
  final goblet = Rx1Catalog.rows().firstWhere(
    (e) => e.id == Rx1Catalog.gobletSquat,
  );

  late _RecordingBackend backend;
  late WorkoutHarness h;

  setUp(() {
    final clock = ManualWorkoutClock();
    backend = _RecordingBackend(clock: clock.now);
    h = WorkoutHarness(backend: backend, clock: clock);
  });
  tearDown(() => h.dispose());

  group('the plan', () {
    test('a replacement is played and kept in the document; it is never a '
        'substitution', () async {
      final release = await h.release(MockBackend.workoutReleaseTwoId);
      final plan = WorkoutPlan.fromRelease(
        release,
      ).withReplacements(<String, ExerciseReleaseSummary>{warmUpItem: wallSit});
      final warmUp = plan.exercises.first;
      expect(warmUp.exercise!.id, Rx1Catalog.wallSit);
      expect(warmUp.displayName, 'Wall sit');
      expect(warmUp.plannedExercise!.id, squatRelease);
      expect(warmUp.exerciseReleaseId, squatRelease);
      expect(plan.replacements.keys, <String>[warmUpItem]);
      expect(substitutionsOf(plan), isEmpty);

      final back = WorkoutPlan.fromJson(plan.toJson());
      expect(back.exercises.first.replacement!.id, Rx1Catalog.wallSit);
      expect(back.exercises.first.plannedExercise!.id, squatRelease);
      final old = plan.toJson()
        ..['exercises'] = <Object?>[
          for (final row in plan.toJson()['exercises'] as List<dynamic>)
            <String, dynamic>{...row as Map<String, dynamic>}
              ..remove('replacement'),
        ];
      expect(
        WorkoutPlan.fromJson(old).exercises.first.replacement,
        isNull,
        reason: 'a document from before RX1 plays the plan',
      );

      expect(
        plan
            .withReplacements(const <String, ExerciseReleaseSummary>{})
            .exercises
            .first
            .exercise!
            .id,
        squatRelease,
      );
    });

    test('the load rule and time mode follow the exercise performed', () async {
      final release = await h.release(MockBackend.workoutReleaseTwoId);
      final plan = WorkoutPlan.fromRelease(release)
          .withReplacements(<String, ExerciseReleaseSummary>{
            pushUpItem: goblet,
          })
          .withEdits(timeMode: true);
      final pushUp = plan.exercises[1];
      expect(pushUp.hasExternalLoad, isTrue);
      expect(
        pushUp.timedSeconds,
        isNull,
        reason: 'a loaded set is counted, never timed',
      );
    });
  });

  group('the workout', () {
    test('starts with the replacement, sends no substitution, and logs the '
        'set under the item\'s session exercise', () async {
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
        replacements: <String, ExerciseReleaseSummary>{warmUpItem: wallSit},
      );
      expect(h.workout!.currentExercise!.displayName, 'Wall sit');
      await h.settle();
      expect(backend.starts.single, isEmpty);
      final current = h.workout!.currentExercise!;
      expect(current.sessionExerciseId, isNotNull);
      expect(current.exerciseReleaseId, squatRelease);
      expect(current.displayName, 'Wall sit', reason: 'after the snapshot');

      await h.controller.logSet(durationSeconds: 60);
      await h.settle();
      final sent = backend.sets.single;
      expect(sent.sessionExerciseId, current.sessionExerciseId);
      expect(sent.durationSeconds, 60);
      final stored = await h.store.load();
      expect(
        stored!.plan.exercises.first.replacement!.id,
        Rx1Catalog.wallSit,
        reason: 'the local session records the exercise performed',
      );
    });
  });

  group('the device store', () {
    test('set, put back, reset, and the sign-out drop them', () async {
      final replacements = h.container.read(
        workoutReplacementsControllerProvider.notifier,
      );
      final scope = workoutEditsScope(
        enrollmentId: 'e1',
        workoutReleaseId: 'r1',
      );
      await replacements.setReplacement(scope, 'i1', wallSit);
      await replacements.setReplacement(scope, 'i2', goblet);
      expect(
        h.container
            .read(workoutReplacementsForScopeProvider(scope))
            .map((k, v) => MapEntry(k, v.id)),
        <String, String>{
          'i1': Rx1Catalog.wallSit,
          'i2': Rx1Catalog.gobletSquat,
        },
      );
      expect(
        h.container.read(
          workoutReplacementsForScopeProvider(
            workoutEditsScope(enrollmentId: null, workoutReleaseId: 'r1'),
          ),
        ),
        isEmpty,
        reason: 'a free workout has its own scope',
      );
      await replacements.setReplacement(scope, 'i2', null);
      expect(h.replacementsStore.value[scope]!.keys, <String>['i1']);
      await replacements.reset(scope);
      expect(h.replacementsStore.value, isEmpty);

      await replacements.setReplacement(scope, 'i1', wallSit);
      await h.controller.forgetForSignOut();
      await Future<void>.delayed(Duration.zero);
      expect(h.container.read(workoutReplacementsControllerProvider), isEmpty);
      expect(h.replacementsStore.value, isEmpty);
    });

    test('the document round-trips; a corrupt one reads as nothing', () {
      final encoded = encodeWorkoutReplacements(
        <String, Map<String, ExerciseReleaseSummary>>{
          'e1:r1': <String, ExerciseReleaseSummary>{'i1': wallSit},
        },
      );
      final decoded = decodeWorkoutReplacements(encoded);
      expect(decoded['e1:r1']!['i1']!.displayName, 'Wall sit');
      expect(decodeWorkoutReplacements('not json'), isEmpty);
      expect(decodeWorkoutReplacements('[]'), isEmpty);
      expect(
        decodeWorkoutReplacements('{"s": {"i1": {"id": 3}, "i2": 4}}'),
        isEmpty,
      );
    });
  });

  test('the catalog is read page by page to the end', () async {
    final rows = await h.container.read(replaceCatalogProvider('en').future);
    expect(rows.map((e) => e.exercise.slug), <String>[
      'bodyweight-squat',
      'push-up',
    ]);
  });
}
