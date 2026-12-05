import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// The mock's `adjust_program_difficulty` and `start_workout` step 9 against
/// rpc-workout-runtime 1.2.0, so the UI is built on the server's ordered
/// behaviour (the same cases FB1 executed over PostgREST).
void main() {
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  late DateTime now;
  late MockBackend backend;
  late String enrollmentId;

  setUp(() async {
    now = DateTime.utc(2026, 9, 2, 9);
    backend = MockBackend(clock: () => now);
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    enrollmentId = enrollment.enrollmentId;
  });

  Future<EnrollmentAdjustment> adjust(
    int level, {
    String id = 'a4000000-0000-4000-8000-000000000001',
    AdjustmentSource source = AdjustmentSource.userChoice,
  }) => backend.adjustProgramDifficulty(
    clientAdjustmentId: id,
    enrollmentId: enrollmentId,
    level: level,
    source: source,
  );

  Future<AzmFailure> failure(Future<Object?> Function() call) async {
    try {
      await call();
    } on AzmFailure catch (failure) {
      return failure;
    }
    fail('expected an AzmFailure');
  }

  test('no row is level 0; a change appends sequence 1 from level 0', () async {
    expect(
      await backend.fetchCurrentAdjustment(enrollmentId: enrollmentId),
      isNull,
    );
    final row = await adjust(1);
    expect(row.created, isTrue);
    expect(row.sequenceNumber, 1);
    expect(row.level, 1);
    expect(row.previousLevel, 0);
    expect(row.ruleVersion, 1);
    final current = await backend.fetchCurrentAdjustment(
      enrollmentId: enrollmentId,
    );
    expect(current!.level, 1);
    expect(current.created, isNull);
  });

  test(
    'a replay returns the stored row; another payload is a mismatch',
    () async {
      final first = await adjust(1);
      final replay = await adjust(1);
      expect(replay.created, isFalse);
      expect(replay.id, first.id);
      final mismatch = await failure(() => adjust(2));
      expect(mismatch.code, AzmErrorCode.idempotencyPayloadMismatch);
      expect(mismatch.details['existing_id'], first.id);
    },
  );

  test(
    'out of range, no change and the rate limit are ADJUSTMENT_INVALID',
    () async {
      final outOfRange = await failure(() => adjust(3));
      expect(outOfRange.code, AzmErrorCode.adjustmentInvalid);
      expect(outOfRange.details['rule'], 'out_of_range');
      final noChange = await failure(() => adjust(0, id: 'n'));
      expect(noChange.details['rule'], 'no_change');

      for (var i = 0; i < 10; i++) {
        await adjust(i.isEven ? 1 : 0, id: 'rate-$i');
      }
      final limited = await failure(() => adjust(-1, id: 'rate-10'));
      expect(limited.details['rule'], 'rate_limit');
      now = now.add(const Duration(hours: 25));
      expect((await adjust(-1, id: 'rate-11')).level, -1);
    },
  );

  test(
    'a left enrolment is ENROLLMENT_NOT_ACTIVE; an unknown one NOT_FOUND',
    () async {
      final missing = await failure(
        () => backend.adjustProgramDifficulty(
          clientAdjustmentId: 'x',
          enrollmentId: 'e0000000-0000-4000-8000-00000000ffff',
          level: 1,
          source: AdjustmentSource.userChoice,
        ),
      );
      expect(missing.code, AzmErrorCode.enrollmentNotFound);
      await backend.leaveProgram(enrollmentId: enrollmentId);
      final left = await failure(() => adjust(1));
      expect(left.code, AzmErrorCode.enrollmentNotActive);
    },
  );

  test('no approved rule is ADJUSTMENT_UNAVAILABLE, a precondition', () async {
    backend.adjustmentAvailable = false;
    final unavailable = await failure(() => adjust(1));
    expect(unavailable.code, AzmErrorCode.adjustmentUnavailable);
    expect(unavailable.kind, AzmErrorKind.precondition);
    expect(unavailable.details['precondition'], 'rule_approved');
  });

  test('undo appends a row with the previous level and source undo', () async {
    final change = await adjust(2);
    final undo = await adjust(
      change.previousLevel,
      id: 'undo-1',
      source: AdjustmentSource.undo,
    );
    expect(undo.level, 0);
    expect(undo.previousLevel, 2);
    expect(undo.sequenceNumber, 2);
    expect(undo.source, AdjustmentSource.undo);
    expect(backend.adjustmentCalls.last['p_source'], 'undo');
  });

  test('start_workout snapshots the level effective at p_started_at', () async {
    await adjust(1);
    final scaled = await backend.startWorkout(
      clientSessionId: 's1000000-0000-4000-8000-000000000001',
      enrollmentId: enrollmentId,
      programDayId: dayTwo,
      startedAt: now,
    );
    PrescriptionSnapshot byKind(BlockKind kind, StartWorkoutResult result) =>
        result.exercises
            .firstWhere((row) => row.prescription.block.kind == kind)
            .prescription;
    final straight = byKind(BlockKind.straight, scaled);
    // rpc-workout-runtime 1.5.0: every new catalog snapshot is version 3.
    expect(straight.snapshotVersion, 3);
    expect((straight.item.targetMin, straight.item.targetMax), (10, 14));
    expect(straight.adjustment!.level, 1);
    expect(straight.adjustment!.applied, isTrue);
    expect(straight.adjustment!.baseTargetMin, 8);
    final warmup = byKind(BlockKind.warmup, scaled);
    expect(warmup.item.targetMin, 60);
    expect(warmup.adjustment!.exempt, 'warmup');
    expect(await backend.fetchSessionAdjustmentLevels(), <String, int>{
      scaled.sessionId: 1,
    });

    // Back to the published targets: the next start is not scaled.
    now = now.add(const Duration(minutes: 20));
    await backend.completeWorkout(
      clientSessionId: scaled.clientSessionId,
      finishedAt: now,
      activeDurationSeconds: 1200,
    );
    now = now.add(const Duration(hours: 1));
    await adjust(0, id: 'back', source: AdjustmentSource.undo);
    final plain = await backend.startWorkout(
      clientSessionId: 's1000000-0000-4000-8000-000000000002',
      enrollmentId: enrollmentId,
      programDayId: dayTwo,
      startedAt: now,
    );
    expect(byKind(BlockKind.straight, plain).item.targetMin, 8);
    expect(byKind(BlockKind.straight, plain).adjustment, isNull);
  });
}
