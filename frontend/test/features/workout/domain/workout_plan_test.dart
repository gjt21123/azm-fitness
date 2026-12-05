import 'dart:convert';

import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/presentation/workout_labels.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';

/// The step sequence is what the player walks, so its rules are pinned here:
/// one work step per set, rests from `rest_seconds`, the block's
/// `rest_between_rounds_seconds` between circuit rounds, no trailing rest.
void main() {
  late MockBackend backend;

  setUp(() => backend = MockBackend());

  test('the day-2 release flattens block-then-item with the right rests', () async {
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: MockBackend.workoutReleaseTwoId,
    );
    final plan = WorkoutPlan.fromRelease(release!);

    expect(plan.exercises.map((e) => e.sortOrder), <int>[1, 2, 3, 4, 5]);
    expect(plan.exercises[1].displayName, 'Push-up');
    expect(plan.hasSnapshot, isFalse);

    final shape = plan.steps
        .map(
          (s) =>
              '${s.isWork ? 'W' : 'R'}${s.exerciseIndex}'
              'r${s.roundNumber}s${s.setNumber}'
              '${s.durationSeconds == null ? '' : '/${s.durationSeconds}'}',
        )
        .toList();
    expect(shape, <String>[
      // warm-up: one timed set, no rest
      'W0r1s1/60',
      // straight: two sets of push-ups, 45 s rest after each
      'W1r1s1', 'R1r1s1/45', 'W1r1s2', 'R1r1s2/45',
      // circuit round 1: squat + 15 s, timed push-up, then 60 s between rounds
      'W2r1s1', 'R2r1s1/15', 'W3r1s1/30', 'R3r1s1/60',
      // circuit round 2: same, and no rest after the last item of the last round
      'W2r2s1', 'R2r2s1/15', 'W3r2s1/30',
      // cool-down: timed, and nothing trails it
      'W4r1s1/45',
    ]);
    expect(plan.workStepCount, 8);
  });

  test('the contract snapshot yields one timed work step', () {
    final result = StartWorkoutResult.fromJson(
      ContractFixtures.decode(ContractFixtures.startWorkoutJson),
    );
    final plan = WorkoutPlan.fromSnapshot(result);
    expect(plan.steps, hasLength(1));
    expect(plan.steps.single.isTimed, isTrue);
    expect(plan.steps.single.durationSeconds, 60);
    expect(plan.hasSnapshot, isTrue);
    expect(plan.exercises.single.block.kind, BlockKind.warmup);
    expect(plan.exercises.single.item.targetKind, TargetKind.duration);
  });

  test(
    'attaching the snapshot keeps the plan and takes the server ids',
    () async {
      final release = await backend.fetchWorkoutRelease(
        locale: 'en',
        workoutReleaseId: MockBackend.workoutReleaseTwoId,
      );
      final predicted = WorkoutPlan.fromRelease(release!);
      final enrollment = await backend.enrollInProgram(
        clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      final started = await backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-000000000012',
        enrollmentId: enrollment.enrollmentId,
        programDayId: 'd1000000-0000-4000-8000-000000000002',
        startedAt: DateTime.now().toUtc(),
      );

      final attached = predicted.attachSnapshot(started);
      expect(attached.hasSnapshot, isTrue);
      expect(attached.steps.length, predicted.steps.length);
      for (final row in started.exercises) {
        expect(
          attached.sessionExerciseIdFor(row.workoutItemId!),
          row.sessionExerciseId,
        );
      }
      // Names loaded from the release survive the attach.
      expect(attached.exercises[1].displayName, 'Push-up');
    },
  );

  test('a snapshot with unexpected rows replaces the prediction', () {
    final result = StartWorkoutResult.fromJson(
      ContractFixtures.decode(ContractFixtures.startWorkoutJson),
    );
    final predicted = WorkoutPlan(
      workoutReleaseId: result.workoutReleaseId!,
      exercises: <PlannedExercise>[
        PlannedExercise(
          sortOrder: 1,
          workoutItemId: 'c1000000-0000-4000-8000-0000000000ff',
          exerciseReleaseId: 'x',
          prescribedExerciseReleaseId: 'x',
          prescription: result.exercises.single.prescription,
        ),
      ],
    );
    final attached = predicted.attachSnapshot(result);
    expect(
      attached.exercises.single.workoutItemId,
      result.exercises.single.workoutItemId,
    );
    expect(attached.hasSnapshot, isTrue);
  });

  test('the plan survives a JSON round trip', () async {
    final release = await backend.fetchWorkoutRelease(
      locale: 'ar',
      workoutReleaseId: MockBackend.workoutReleaseTwoId,
    );
    final plan = WorkoutPlan.fromRelease(release!);
    final restored = WorkoutPlan.fromJson(
      jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>,
    );
    expect(restored.steps.length, plan.steps.length);
    expect(restored.title, 'أساسيات الجسم كامل');
    expect(restored.exercises[1].displayName, 'تمرين الضغط');
    expect(
      restored.exercises.map((e) => e.prescription.toJson()),
      plan.exercises.map((e) => e.prescription.toJson()),
    );
  });

  test('a trailing rest is never emitted', () {
    final snapshot = PrescriptionSnapshot(
      snapshotVersion: 1,
      block: const BlockSnapshot(
        sortOrder: 1,
        kind: BlockKind.straight,
        rounds: 1,
        restBetweenRoundsSeconds: 0,
      ),
      item: const ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 8,
        sets: 3,
        restSeconds: 30,
      ),
    );
    final steps = WorkoutPlan.buildSteps(<PlannedExercise>[
      PlannedExercise(
        sortOrder: 1,
        workoutItemId: 'i',
        exerciseReleaseId: 'e',
        prescribedExerciseReleaseId: 'e',
        prescription: snapshot,
      ),
    ]);
    expect(steps.map((s) => s.kind), <WorkoutStepKind>[
      WorkoutStepKind.work,
      WorkoutStepKind.rest,
      WorkoutStepKind.work,
      WorkoutStepKind.rest,
      WorkoutStepKind.work,
    ]);
  });

  group('PlannedExercise.hasExternalLoad (SF3-A3)', () {
    final prescription = PrescriptionSnapshot(
      snapshotVersion: 1,
      block: const BlockSnapshot(
        sortOrder: 1,
        kind: BlockKind.straight,
        rounds: 1,
        restBetweenRoundsSeconds: 0,
      ),
      item: const ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 8,
        sets: 2,
        restSeconds: 45,
      ),
    );

    ExerciseReleaseSummary exerciseWith(List<ExerciseEquipment> equipment) =>
        ExerciseReleaseSummary(
          id: 'r',
          exerciseId: 'e',
          releaseNumber: 1,
          difficulty: ExerciseDifficulty.beginner,
          exercise: const SlugRef(slug: 'x'),
          equipment: equipment,
        );

    PlannedExercise plannedWith(ExerciseReleaseSummary? exercise) =>
        PlannedExercise(
          sortOrder: 1,
          workoutItemId: 'i',
          exerciseReleaseId: 'r',
          prescribedExerciseReleaseId: 'r',
          prescription: prescription,
          exercise: exercise,
        );

    test('a bodyweight exercise (empty equipment) has none', () {
      expect(plannedWith(exerciseWith(const [])).hasExternalLoad, isFalse);
    });

    test('a loaded exercise has one', () {
      expect(
        plannedWith(
          exerciseWith(<ExerciseEquipment>[
            ExerciseEquipment(
              requirement: EquipmentRequirement.required,
              equipment: const CodeRef(code: 'dumbbells'),
            ),
          ]),
        ).hasExternalLoad,
        isTrue,
      );
    });

    test('no exercise summary yet defaults to showing a load input', () {
      expect(plannedWith(null).hasExternalLoad, isTrue);
    });

    test('a substituted item follows the substitute, not the prescribed '
        'exercise', () {
      final bodyweight = plannedWith(exerciseWith(const []));
      expect(bodyweight.hasExternalLoad, isFalse);

      final loaded = exerciseWith(<ExerciseEquipment>[
        ExerciseEquipment(
          requirement: EquipmentRequirement.required,
          equipment: const CodeRef(code: 'kettlebell'),
        ),
      ]);
      final substituted = bodyweight.copyWith(exercise: loaded);
      expect(substituted.hasExternalLoad, isTrue);
    });
  });

  test('the free, genuinely loaded fixture decodes with a load', () async {
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: FreeWorkoutFixtures.dumbbellUpperReleaseId,
    );
    final plan = WorkoutPlan.fromRelease(release!);
    expect(plan.exercises.single.hasExternalLoad, isTrue);
    expect(plan.exercises.single.displayName, 'Dumbbell shoulder press');
  });

  test('D-055 C26: Restart goes back to the first set of the exercise on '
      'screen; on a rest, of the exercise that comes next', () async {
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: MockBackend.workoutReleaseTwoId,
    );
    final plan = WorkoutPlan.fromRelease(release!);
    // Steps: W0 | W1s1 R W1s2 R | W2r1 R W3r1 R | W2r2 R W3r2 | W4.
    expect(plan.restartStepFor(0), 0);
    expect(plan.restartStepFor(3), 1, reason: 'second push-up set');
    expect(plan.restartStepFor(2), 1, reason: 'rest between two sets');
    expect(plan.restartStepFor(4), 5, reason: 'rest before the circuit');
    expect(plan.restartStepFor(9), 9, reason: 'circuit round 2');
    expect(plan.restartStepFor(99), 12);
  });

  test('PF1-F03: a replaced item plays its target in the replacement\'s '
      'unit; the snapshot and the step count stay', () {
    ExerciseReleaseSummary row(String slug, {bool hold = false}) =>
        Rx1Catalog.exercise(
          id: 'r-$slug',
          exerciseId: 'e-$slug',
          slug: slug,
          difficulty: 'beginner',
          name: slug,
          primary: const <String>['quadriceps'],
          hold: hold,
        );
    final squat = row('bodyweight-squat');
    final plank = row('plank', hold: true);
    const prescription = PrescriptionSnapshot(
      snapshotVersion: 3,
      block: BlockSnapshot(
        sortOrder: 1,
        kind: BlockKind.straight,
        rounds: 1,
        restBetweenRoundsSeconds: 0,
      ),
      item: ItemSnapshot(
        sortOrder: 1,
        targetKind: TargetKind.reps,
        targetMin: 12,
        targetMax: 12,
        sets: 2,
        restSeconds: 30,
        perSide: true,
        targetRpe: 7,
      ),
    );
    final plan = WorkoutPlan(
      workoutReleaseId: 'w',
      title: 't',
      exercises: <PlannedExercise>[
        PlannedExercise(
          sortOrder: 1,
          workoutItemId: 'i1',
          exerciseReleaseId: squat.id,
          prescribedExerciseReleaseId: squat.id,
          prescription: prescription,
          exercise: squat,
        ),
      ],
    );
    final replaced = plan.withReplacements(<String, ExerciseReleaseSummary>{
      'i1': plank,
    });
    final item = replaced.exercises.single.item;
    expect(item.targetKind, TargetKind.duration);
    expect(item.targetMin, 25, reason: '12 reps × 2 s, up to 25 s');
    expect(item.perSide, isTrue);
    expect(item.targetRpe, 7);
    expect(replaced.steps.length, plan.steps.length);
    expect(replaced.steps.first.durationSeconds, 25);
    expect(
      replaced.exercises.single.prescribedItem.targetKind,
      TargetKind.reps,
    );
    // An edit is made in the prescribed kind and then converted.
    final edited = replaced.withEdits(targets: <String, num>{'i1': 20});
    expect(edited.exercises.single.item.targetMin, 40);
    // Time mode does not apply to the timed replacement.
    expect(replaced.withEdits(timeMode: true).isTimeMode, isFalse);
    // Back to the planned exercise, back to reps.
    final back = replaced.withReplacements(
      const <String, ExerciseReleaseSummary>{},
    );
    expect(back.exercises.single.item.targetKind, TargetKind.reps);
    expect(formatNumber(back.exercises.single.item.targetMin!), '12');
  });

  test('CL1a-F04: the offline prediction is snapshot v3 and keeps per_side '
      'and target_rpe', () async {
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: MockBackend.workoutReleaseTwoId,
    );
    final plan = WorkoutPlan.fromRelease(release!);
    expect(plan.exercises.first.prescription.snapshotVersion, 3);
    final json = jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>;
    final back = WorkoutPlan.fromJson(json);
    expect(back.exercises.first.prescription.snapshotVersion, 3);
  });
}
