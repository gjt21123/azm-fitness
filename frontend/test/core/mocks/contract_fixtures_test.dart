import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/json_normalizer.dart';

/// Proves the DTOs are lossless against the payloads in
/// `contracts/backend/*.md` — the same shapes S06 proved end to end on the
/// development project (BC-06). A field the models silently drop would show up
/// here as a missing key.
void main() {
  group('data access fixtures', () {
    test('published exercise release survives a round trip', () {
      final raw = ContractFixtures.exerciseReleaseArabicJson;
      final model = ExerciseReleaseSummary.fromJson(
        ContractFixtures.decode(raw),
      );

      expect(normalizedModel(model.toJson()), normalizedContract(raw));

      // Spot-check the semantics the UI depends on.
      expect(model.displayName, 'سكوات بوزن الجسم');
      expect(model.muscles.first.muscleGroup.code, 'quadriceps');
      expect(model.equipment, isEmpty);
      expect(
        model.media.single.asset.storageProvider,
        MediaStorageProvider.bundledPlaceholder,
      );
      expect(
        model.media.single.asset.needsSignedUrl,
        isFalse,
        reason:
            'a bundled placeholder is loaded from the app, not from Storage',
      );
    });

    test('active enrollment with schedule survives a round trip', () {
      final raw = ContractFixtures.activeEnrollmentJson;
      final model = ProgramEnrollmentView.fromJson(
        ContractFixtures.decode(raw),
      );

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.status, EnrollmentStatus.active);
      expect(model.release.days.map((day) => day.dayNumber), <int>[1, 4]);
      expect(
        model.startedOn,
        '2026-09-02',
        reason: 'started_on is a local calendar date, not an instant',
      );
    });

    test('profile after onboarding survives a round trip', () {
      final raw = ContractFixtures.profileJson;
      final model = Profile.fromJson(ContractFixtures.decode(raw));

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.isOnboarded, isTrue);
      expect(model.unitSystem, UnitSystem.metric);
      expect(model.onboardingCompletedAt!.isUtc, isTrue);
    });
  });

  group('RPC fixtures', () {
    test('enroll_in_program response survives a round trip', () {
      final raw = ContractFixtures.enrollInProgramJson;
      final model = EnrollInProgramResult.fromJson(
        ContractFixtures.decode(raw),
      );

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.created, isTrue);
      expect(model.status, EnrollmentStatus.active);
    });

    test('leave_program response survives a round trip', () {
      final raw = ContractFixtures.leaveProgramJson;
      final model = LeaveProgramResult.fromJson(ContractFixtures.decode(raw));

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.alreadyAbandoned, isFalse);
      expect(model.status, EnrollmentStatus.abandoned);
    });

    test('start_workout response survives a round trip', () {
      final raw = ContractFixtures.startWorkoutJson;
      final model = StartWorkoutResult.fromJson(ContractFixtures.decode(raw));

      expect(normalizedModel(model.toJson()), normalizedContract(raw));

      final exercise = model.exercises.single;
      expect(exercise.isSubstituted, isFalse);
      expect(exercise.substitutionReason, isNull);
      expect(exercise.prescription.snapshotVersion, 1);
      // Both enums are published by `data-access.v1.md` 1.0.3, which closed
      // the S05 gap that left them bare strings.
      expect(exercise.prescription.block.kind, BlockKind.warmup);
      expect(exercise.prescription.item.targetKind, TargetKind.duration);
      expect(exercise.prescription.item.targetMin, 60);
      expect(exercise.prescription.item.targetMax, isNull);
    });

    test('record_set_logs response survives a round trip', () {
      final raw = ContractFixtures.recordSetLogsJson;
      final model = RecordSetLogsResult.fromJson(ContractFixtures.decode(raw));

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.results.map((r) => r.outcome), <SetLogOutcome>[
        SetLogOutcome.created,
        SetLogOutcome.unchanged,
      ]);
    });

    test('complete_workout response survives a round trip', () {
      final raw = ContractFixtures.completeWorkoutJson;
      final model = CompleteWorkoutResult.fromJson(
        ContractFixtures.decode(raw),
      );

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.totals.completedSets, 9);
      expect(model.totals.skippedSets, 1);
      expect(model.totals.totalVolumeKg, 0);
      expect(model.finishedLocalDate, '2026-09-02');
      expect(model.enrollment!.status, EnrollmentStatus.active);
      expect(model.enrollment!.completedAt, isNull);
    });

    test('abandon_workout response survives a round trip', () {
      final raw = ContractFixtures.abandonWorkoutJson;
      final model = AbandonWorkoutResult.fromJson(ContractFixtures.decode(raw));

      expect(normalizedModel(model.toJson()), normalizedContract(raw));
      expect(model.status, WorkoutSessionStatus.abandoned);
      expect(model.alreadyAbandoned, isFalse);
    });
  });

  group('S13 frontend-owned fixtures', () {
    test('workout releases survive a round trip in both locales', () {
      for (final raw in <String>[
        ContractFixtures.workoutReleaseOneEnglishJson,
        ContractFixtures.workoutReleaseOneArabicJson,
        ContractFixtures.workoutReleaseTwoEnglishJson,
        ContractFixtures.workoutReleaseTwoArabicJson,
      ]) {
        final model = WorkoutReleaseView.fromJson(ContractFixtures.decode(raw));
        expect(normalizedModel(model.toJson()), normalizedContract(raw));
        for (final block in model.blocks) {
          expect(block.blockKind, isNot(BlockKind.unknown));
          for (final item in block.items) {
            expect(item.targetKind, isNot(TargetKind.unknown));
          }
        }
      }
    });

    test('the day-1 release matches the contract start_workout snapshot', () {
      final release = WorkoutReleaseView.fromJson(
        ContractFixtures.decode(ContractFixtures.workoutReleaseOneEnglishJson),
      );
      final snapshot = StartWorkoutResult.fromJson(
        ContractFixtures.decode(ContractFixtures.startWorkoutJson),
      ).exercises.single;
      final item = release.blocks.single.items.single;
      expect(
        release.id,
        snapshot.prescription.block.sortOrder == 1
            ? 'b1000000-0000-4000-8000-000000000001'
            : null,
      );
      expect(item.id, snapshot.workoutItemId);
      expect(item.exerciseReleaseId, snapshot.exerciseReleaseId);
      expect(item.targetKind, snapshot.prescription.item.targetKind);
      expect(item.targetMin, snapshot.prescription.item.targetMin);
      expect(item.sets, snapshot.prescription.item.sets);
      expect(release.blocks.single.blockKind, snapshot.prescription.block.kind);
    });

    test('published programs survive a round trip', () {
      for (final raw in <String>[
        ContractFixtures.publishedProgramReleasesEnglishJson,
        ContractFixtures.publishedProgramReleasesArabicJson,
      ]) {
        final rows = ContractFixtures.decodeList(raw);
        final models = rows.map(ProgramReleaseView.fromJson).toList();
        expect(
          models.map((m) => normalizedModel(m.toJson())).toList(),
          normalizeJson(rows),
        );
        expect(models.first.id, '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d');
      }
    });
  });

  test('every fixture id parses as a UUID', () {
    // Replaces the S05-D05 assertion that two ids were deliberately malformed.
    // `data-access.v1.md` 1.0.2 and `rpc-workout-runtime.v1.md` 1.0.1 fixed
    // them, so the guard is inverted: any id in any fixture must now be
    // parseable, which catches a new `w…`-style id in any future contract.
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    );
    final ids = <String>[];

    void collect(Object? node) {
      if (node is Map) {
        node.forEach((key, dynamic value) {
          if (value is String && key.toString().endsWith('id')) ids.add(value);
          collect(value);
        });
      } else if (node is List) {
        node.forEach(collect);
      }
    }

    for (final raw in <String>[
      ContractFixtures.exerciseReleaseArabicJson,
      ContractFixtures.exerciseReleaseEnglishJson,
      ContractFixtures.exerciseReleaseDetailArabicJson,
      ContractFixtures.secondExerciseReleaseDetailArabicJson,
      ContractFixtures.activeEnrollmentJson,
      ContractFixtures.profileJson,
      ContractFixtures.startWorkoutJson,
      ContractFixtures.completeWorkoutJson,
      ContractFixtures.workoutReleaseOneEnglishJson,
      ContractFixtures.workoutReleaseTwoEnglishJson,
    ]) {
      collect(ContractFixtures.decode(raw));
    }
    for (final raw in <String>[
      ContractFixtures.publishedProgramReleasesEnglishJson,
    ]) {
      collect(ContractFixtures.decodeList(raw));
    }

    expect(ids, isNotEmpty);
    for (final id in ids) {
      expect(uuid.hasMatch(id), isTrue, reason: '$id is not a parseable UUID');
    }
  });

  test('the detail fixture adds only the detail fields', () {
    final raw = ContractFixtures.exerciseReleaseDetailArabicJson;
    final model = ExerciseReleaseSummary.fromJson(ContractFixtures.decode(raw));

    expect(normalizedModel(model.toJson()), normalizedContract(raw));
    expect(model.translation!.instructionSteps, hasLength(3));
    expect(model.translation!.coachingCues, hasLength(1));
    expect(model.alternatives, hasLength(1));

    // The list read does not select them, and `null` says so: an empty list
    // would claim the server answered "none".
    final listModel = ExerciseReleaseSummary.fromJson(
      ContractFixtures.decode(ContractFixtures.exerciseReleaseArabicJson),
    );
    expect(listModel.translation!.instructionSteps, isNull);
    expect(listModel.alternatives, isNull);
  });

  test('an enum value this build does not know is data, not a crash', () {
    // `data-access.v1.md`: adding an enum value is a minor bump, so a client
    // must keep rendering the rest of the row.
    final model = ExerciseReleaseSummary.fromJson(<String, dynamic>{
      'id': '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03',
      'exercise_id': '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e12',
      'release_number': 1,
      'difficulty': 'elite',
      'exercise': <String, dynamic>{'slug': 'future-exercise'},
      'muscles': <dynamic>[
        <String, dynamic>{
          'role': 'stabiliser',
          'muscle_group': <String, dynamic>{'code': 'forearms'},
        },
      ],
      'media': <dynamic>[
        <String, dynamic>{
          'media_role': 'loop_video',
          'asset': <String, dynamic>{
            'storage_provider': 'cdn',
            'media_kind': 'animation',
          },
        },
      ],
    });

    expect(model.difficulty, ExerciseDifficulty.unknown);
    expect(model.muscles.single.role, MuscleRole.unknown);
    expect(model.muscles.single.muscleGroup.code, 'forearms');
    expect(model.media.single.mediaRole, MediaRole.unknown);
    expect(
      model.media.single.asset.storageProvider,
      MediaStorageProvider.unknown,
    );
    expect(model.media.single.asset.needsSignedUrl, isFalse);
  });
}
