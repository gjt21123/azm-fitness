import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:flutter_test/flutter_test.dart';

/// `start_free_workout` on the mock, in the ordered behaviour of
/// rpc-workout-runtime 1.1.0 (RFC-0003 §2.2), plus the read by client id
/// (data-access 1.1.0) and `"enrollment": null` on completion.
void main() {
  final now = DateTime.utc(2026, 10, 22, 9);
  final free = FreeWorkoutFixtures.fullBodyAReleaseId;
  final premium = FreeWorkoutFixtures.premiumReleaseId;
  late MockBackend backend;

  setUp(() => backend = MockBackend(clock: () => now));

  Future<StartWorkoutResult> startFree(
    String clientSessionId, {
    String? releaseId,
    DateTime? startedAt,
  }) => backend.startFreeWorkout(
    clientSessionId: clientSessionId,
    workoutReleaseId: releaseId ?? free,
    startedAt: startedAt ?? now,
  );

  Matcher failsWith(AzmErrorCode code) => throwsA(
    isA<AzmFailure>().having((failure) => failure.code, 'code', code),
  );

  test('creates a session with no enrolment and no day, and replays it '
      'unchanged whatever its status', () async {
    final first = await startFree('free-1');
    expect(first.created, isTrue);
    expect(first.enrollmentId, isNull);
    expect(first.programDayId, isNull);
    expect(first.workoutReleaseId, free);
    expect(first.exercises, isNotEmpty);

    final replay = await startFree('free-1');
    expect(replay.created, isFalse);
    expect(replay.sessionId, first.sessionId);

    await backend.completeWorkout(
      clientSessionId: 'free-1',
      finishedAt: now.add(const Duration(minutes: 1)),
      activeDurationSeconds: 60,
    );
    final afterClose = await startFree('free-1');
    expect(afterClose.created, isFalse);
    expect(afterClose.status, WorkoutSessionStatus.completed);
  });

  test('the snapshot is the one a programme start of the same items '
      'produces, at level 0 (FB1-D02: never scaled)', () async {
    final result = await startFree('free-1');
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: free,
    );
    final items = <String, ({int sets, num? targetMin, num? targetMax})>{
      for (final block in release!.blocks)
        for (final item in block.items)
          item.id: (
            sets: item.sets,
            targetMin: item.targetMin,
            targetMax: item.targetMax,
          ),
    };
    expect(result.exercises.map((e) => e.workoutItemId).toSet(), items.keys);
    for (final row in result.exercises) {
      final item = items[row.workoutItemId]!;
      expect(row.prescription.item.sets, item.sets);
      expect(row.prescription.item.targetMin, item.targetMin);
      expect(row.prescription.item.targetMax, item.targetMax);
      expect(row.exerciseReleaseId, row.prescribedExerciseReleaseId);
    }
  });

  test(
    'step 3: a programme id, or another release under the same id, is '
    'IDEMPOTENCY_PAYLOAD_MISMATCH; start_workout refuses a free id',
    () async {
      final enrollment = await backend.enrollInProgram(
        clientEnrollmentId: 'enr-1',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      await backend.startWorkout(
        clientSessionId: 'prog-1',
        enrollmentId: enrollment.enrollmentId,
        programDayId: 'd1000000-0000-4000-8000-000000000001',
        startedAt: now,
      );
      await expectLater(
        startFree('prog-1'),
        failsWith(AzmErrorCode.idempotencyPayloadMismatch),
      );
      await backend.abandonWorkout(clientSessionId: 'prog-1', finishedAt: now);

      await startFree('free-1');
      await expectLater(
        startFree('free-1', releaseId: FreeWorkoutFixtures.releaseIdAt(1)),
        failsWith(AzmErrorCode.idempotencyPayloadMismatch),
      );
      await expectLater(
        backend.startWorkout(
          clientSessionId: 'free-1',
          enrollmentId: enrollment.enrollmentId,
          programDayId: 'd1000000-0000-4000-8000-000000000001',
          startedAt: now,
        ),
        failsWith(AzmErrorCode.idempotencyPayloadMismatch),
      );
    },
  );

  test('step 4: a guest without consents gets ONBOARDING_INCOMPLETE with '
      'missing consents only; with them, no goal or level is needed', () async {
    await backend.signInAsGuest();
    try {
      await startFree('free-1');
      fail('expected ONBOARDING_INCOMPLETE');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.onboardingIncomplete);
      expect(failure.details['missing'], <String>['consents']);
    }

    final documents = await backend.fetchCurrentLegalDocuments(locale: 'en');
    await backend.insertConsents(documents.map((d) => d.id).toList());
    final result = await startFree('free-1');
    expect(result.created, isTrue);
  });

  test('step 5: an unknown release is not_found', () async {
    try {
      await startFree('free-1', releaseId: 'no-such-release');
      fail('expected RELEASE_NOT_AVAILABLE');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.releaseNotAvailable);
      expect(failure.details['reason'], 'not_found');
      expect(failure.details['workout_release_id'], 'no-such-release');
    }
  });

  test('step 5: a retirement or an unlisting refuses a new start but lets an '
      'offline start from before it land', () async {
    final retiredAt = now.subtract(const Duration(hours: 1));
    backend.retireFreeWorkoutRelease(free, at: retiredAt);
    try {
      await startFree('free-new');
      fail('expected RELEASE_NOT_AVAILABLE');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.releaseNotAvailable);
      expect(failure.details['reason'], 'not_published');
    }
    final offline = await startFree(
      'free-offline',
      startedAt: retiredAt.subtract(const Duration(minutes: 30)),
    );
    expect(offline.created, isTrue);
    await backend.abandonWorkout(
      clientSessionId: 'free-offline',
      finishedAt: now,
    );

    final other = FreeWorkoutFixtures.releaseIdAt(1);
    final unlistedAt = now.subtract(const Duration(days: 2));
    backend.unlistFreeWorkout(other, at: unlistedAt);
    try {
      await startFree('free-new-2', releaseId: other);
      fail('expected RELEASE_NOT_AVAILABLE');
    } on AzmFailure catch (failure) {
      expect(failure.details['reason'], 'not_listed');
    }
    final lateReplay = await startFree(
      'free-offline-2',
      releaseId: other,
      startedAt: unlistedAt.subtract(const Duration(minutes: 1)),
    );
    expect(lateReplay.created, isTrue);
  });

  test('step 6: a Premium listing needs an effective grant, judged now for '
      'every start the server has not seen', () async {
    try {
      await startFree('free-1', releaseId: premium);
      fail('expected ENTITLEMENT_REQUIRED');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.entitlementRequired);
      expect(failure.details['entitlement_key'], 'premium');
      expect(failure.details['workout_id'], FreeWorkoutFixtures.workoutIdAt(2));
    }

    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'founders-v1:test',
        validFrom: now.subtract(const Duration(days: 1)),
        validUntil: now.add(const Duration(days: 1)),
      ),
    ];
    expect((await startFree('free-1', releaseId: premium)).created, isTrue);

    // The grant lapses. A session the server already holds replays (step 3
    // precedes step 6, as in 20261021180001); a start the server has not
    // seen yet, such as an offline one, is judged now and refused.
    backend.premiumGrants = <PremiumGrant>[];
    final replay = await startFree('free-1', releaseId: premium);
    expect(replay.created, isFalse);
    await backend.abandonWorkout(clientSessionId: 'free-1', finishedAt: now);
    await expectLater(
      startFree(
        'free-offline',
        releaseId: premium,
        startedAt: now.subtract(const Duration(days: 2)),
      ),
      failsWith(AzmErrorCode.entitlementRequired),
    );
  });

  test('step 7: another active session of either kind is '
      'SESSION_ACTIVE_EXISTS naming it', () async {
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: 'enr-1',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await backend.startWorkout(
      clientSessionId: 'prog-1',
      enrollmentId: enrollment.enrollmentId,
      programDayId: 'd1000000-0000-4000-8000-000000000001',
      startedAt: now,
    );
    try {
      await startFree('free-1');
      fail('expected SESSION_ACTIVE_EXISTS');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.sessionActiveExists);
      expect(failure.details['client_session_id'], 'prog-1');
    }
    await backend.abandonWorkout(clientSessionId: 'prog-1', finishedAt: now);

    await startFree('free-1');
    try {
      await backend.startWorkout(
        clientSessionId: 'prog-2',
        enrollmentId: enrollment.enrollmentId,
        programDayId: 'd1000000-0000-4000-8000-000000000001',
        startedAt: now,
      );
      fail('expected SESSION_ACTIVE_EXISTS');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.sessionActiveExists);
      expect(failure.details['client_session_id'], 'free-1');
    }
  });

  test('step 8: a start outside [now - 14 days, now + 5 min] is '
      'TIMESTAMP_OUT_OF_RANGE', () async {
    await expectLater(
      startFree('free-1', startedAt: now.subtract(const Duration(days: 15))),
      failsWith(AzmErrorCode.timestampOutOfRange),
    );
    await expectLater(
      startFree('free-2', startedAt: now.add(const Duration(minutes: 6))),
      failsWith(AzmErrorCode.timestampOutOfRange),
    );
  });

  test('complete_workout answers "enrollment": null; the read by client id '
      'finds a free session and nothing for an unknown id', () async {
    await startFree(
      'free-1',
      startedAt: now.subtract(const Duration(minutes: 20)),
    );
    final completed = await backend.completeWorkout(
      clientSessionId: 'free-1',
      finishedAt: now,
      activeDurationSeconds: 900,
    );
    expect(completed.enrollment, isNull);
    expect(completed.toJson()['enrollment'], isNull);

    final replay = await backend.completeWorkout(
      clientSessionId: 'free-1',
      finishedAt: now,
      activeDurationSeconds: 900,
    );
    expect(replay.alreadyCompleted, isTrue);
    expect(replay.enrollment, isNull);

    final row = await backend.fetchSessionByClientId('free-1');
    expect(row, isNotNull);
    expect(row!.isFree, isTrue);
    expect(row.enrollmentId, isNull);
    expect(row.status, WorkoutSessionStatus.completed);
    expect(row.finishedLocalDate, isNotNull);
    expect(await backend.fetchSessionByClientId('unknown'), isNull);
  });
}
