import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/programs/presentation/program_day_labels.dart';
import 'package:azm_app/features/progress/application/report_math.dart';
import 'package:azm_app/features/workout/domain/workout_edits.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/presentation/voice_cues.dart';
import 'package:azm_app/features/workout/presentation/workout_labels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF2's pure rules: LG1's minute label (REA4 C2), CL1a-F04's snapshot v3
/// labels and switch-sides flag, and PRG1-F03's partial training days
/// (RFC-0010 §D.3).
void main() {
  final en = lookupAppL10n(const Locale('en'));
  final ar = lookupAppL10n(const Locale('ar'));

  ItemSnapshot item({
    TargetKind kind = TargetKind.reps,
    num value = 10,
    bool perSide = false,
    int? rpe,
  }) => ItemSnapshot(
    sortOrder: 1,
    targetKind: kind,
    targetMin: value,
    targetMax: value,
    sets: 1,
    restSeconds: 0,
    perSide: perSide,
    targetRpe: rpe,
  );

  group('LG1 one rounded-up minute label (C2)', () {
    test('programme days and free workouts round up the same way', () {
      expect(workoutMinutesFor(0), 0);
      expect(workoutMinutesFor(1), 1);
      expect(workoutMinutesFor(60), 1);
      expect(workoutMinutesFor(61), 2);
      expect(workoutMinutesFor(869), 15);
      for (final seconds in <int>[1, 59, 60, 61, 449, 450, 869, 900]) {
        expect(workoutMinutes(seconds), workoutMinutesFor(seconds));
      }
    });
  });

  group('CL1a-F04 snapshot v3 in the labels', () {
    test('"each side" follows a per-side target in both languages', () {
      expect(compactTarget(en, item(perSide: true)), '×10 each side');
      expect(compactTarget(en, item()), '×10');
      expect(targetLabel(en, item(perSide: true)), contains('each side'));
      expect(compactTarget(ar, item(perSide: true)), '×10 لكل جانب');
      expect(
        compactTarget(
          en,
          item(kind: TargetKind.duration, value: 30, perSide: true),
        ),
        '00:30 each side',
      );
    });

    test('an edit and time mode keep per_side and target_rpe', () {
      final source = item(perSide: true, rpe: 7);
      final edited = effectiveItem(source, target: 12);
      expect(edited.perSide, isTrue);
      expect(edited.targetRpe, 7);
      final timed = effectiveItem(source, timedSeconds: 30);
      expect(timed.perSide, isTrue);
      expect(timed.targetRpe, 7);
    });

    test('the switch-sides cue reads the item\'s per_side', () {
      PlannedExercise planned(bool perSide) => PlannedExercise(
        sortOrder: 1,
        workoutItemId: 'i1',
        exerciseReleaseId: 'r1',
        prescribedExerciseReleaseId: 'r1',
        prescription: PrescriptionSnapshot(
          snapshotVersion: 3,
          block: const BlockSnapshot(
            sortOrder: 1,
            kind: BlockKind.straight,
            rounds: 1,
            restBetweenRoundsSeconds: 0,
          ),
          item: item(kind: TargetKind.duration, value: 40, perSide: perSide),
        ),
      );
      expect(exerciseIsPerSide(planned(true)), isTrue);
      expect(exerciseIsPerSide(planned(false)), isFalse);
      expect(exerciseIsPerSide(null), isFalse);
    });

    test('the RPE line reads its number', () {
      expect(en.pf2TargetRpe(7), 'Effort: up to 7 out of 10');
    });
  });

  group('PRG1-F03 partial sessions are training days (RFC-0010 §D.3)', () {
    WorkoutSessionSummary session(
      String id,
      WorkoutSessionStatus status,
      String? localDate,
    ) => WorkoutSessionSummary(
      id: id,
      clientSessionId: 'c-$id',
      planDayId: null,
      status: status,
      startedAt: DateTime.utc(2026, 10, 20, 8),
      finishedAt: status == WorkoutSessionStatus.active
          ? null
          : DateTime.utc(2026, 10, 20, 8, 20),
      finishedLocalDate: localDate,
    );

    test('completed and partial count; abandoned and active do not', () {
      final sessions = <WorkoutSessionSummary>[
        session('c', WorkoutSessionStatus.completed, '2026-10-20'),
        session('p', WorkoutSessionStatus.partial, '2026-10-21'),
        session('a', WorkoutSessionStatus.abandoned, '2026-10-22'),
        session('x', WorkoutSessionStatus.active, null),
      ];
      expect(completedDay(sessions[1]), DateTime(2026, 10, 21));
      expect(completedDay(sessions[2]), isNull);
      expect(completedDay(sessions[3]), isNull);
      expect(completedDays(sessions), <DateTime>{
        DateTime(2026, 10, 20),
        DateTime(2026, 10, 21),
      });
    });

    test('the week header counts the partial session', () {
      final weeks = weeklySummaries(<WorkoutSessionSummary>[
        session('c', WorkoutSessionStatus.completed, '2026-10-20'),
        session('p', WorkoutSessionStatus.partial, '2026-10-21'),
        session('a', WorkoutSessionStatus.abandoned, '2026-10-21'),
      ], firstWeekday: DateTime.sunday);
      expect(weeks, hasLength(1));
      expect(weeks.single.completedCount, 2);
      expect(weeks.single.sessions, hasLength(3));
      expect(weeks.single.elapsed, const Duration(minutes: 40));
    });
  });
}
