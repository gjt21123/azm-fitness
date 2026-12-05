import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:flutter_test/flutter_test.dart';

/// FW3 (RFC-0003 §6.3, S18 rule): the mock replays the exact call sequence
/// FW3 sent to the development project and must answer the numbers the
/// server answered. The expectations are **not derived from the mock**: they
/// are the server's own responses, recorded on 2026-10-22 in
/// `docs/handoffs/evidence/fw3/server-result.json` (PostgREST, synthetic
/// guest, deleted afterwards) and `rolled-back-result.json` (one rolled-back
/// transaction). The side-by-side table is
/// `docs/handoffs/evidence/fw3/mock-vs-server.md`.
void main() {
  // The live run's base instant: the offline workout began an hour before
  // the replay reached the server.
  final base = DateTime.utc(2026, 10, 22, 16, 2, 33);
  final now = base.add(const Duration(hours: 1));
  DateTime at(int minutes) => base.add(Duration(minutes: minutes));
  const dayOne = 'd1000000-0000-4000-8000-000000000001';
  final freeA = FreeWorkoutFixtures.fullBodyAReleaseId;
  final freeB = FreeWorkoutFixtures.releaseIdAt(1);
  final premium = FreeWorkoutFixtures.premiumReleaseId;
  late MockBackend backend;

  setUp(() => backend = MockBackend(clock: () => now));

  Matcher failsWith(AzmErrorCode code) => throwsA(
    isA<AzmFailure>().having((failure) => failure.code, 'code', code),
  );

  SetLogInput set(
    String id,
    String exercise,
    int number, {
    int? reps,
    num? loadKg,
    int? durationSeconds,
    bool skipped = false,
    required DateTime performedAt,
  }) => SetLogInput(
    clientSetId: id,
    sessionExerciseId: exercise,
    setNumber: number,
    completionState: skipped
        ? SetCompletionState.skipped
        : SetCompletionState.completed,
    reps: reps,
    loadKg: loadKg,
    durationSeconds: durationSeconds,
    performedAt: performedAt,
  );

  test('the free-workout call sequence answers the server\'s totals, read '
      'models and history (postgrest-live.mjs)', () async {
    // F1: an offline free workout. On reconnect the stored document replays
    // start, two late set batches, then (first responses lost) all three
    // again, then the completion and its replay.
    Future<StartWorkoutResult> startF1() => backend.startFreeWorkout(
      clientSessionId: 'f1',
      workoutReleaseId: freeA,
      startedAt: at(0),
    );
    final f1 = await startF1();
    expect(f1.created, isTrue);
    expect(f1.enrollmentId, isNull);
    expect(f1.programDayId, isNull);
    final ex = f1.exercises.map((e) => e.sessionExerciseId).toList();
    expect(ex.length, greaterThanOrEqualTo(3));
    final batch1 = <SetLogInput>[
      set('f1-1', ex[0], 1, reps: 12, loadKg: 10, performedAt: at(5)),
      set('f1-2', ex[0], 2, reps: 10, loadKg: 10, performedAt: at(8)),
    ];
    final batch2 = <SetLogInput>[
      set('f1-3', ex[1], 1, durationSeconds: 45, performedAt: at(12)),
      set('f1-4', ex[0], 3, skipped: true, performedAt: at(14)),
      set('f1-5', ex[2], 1, reps: 15, performedAt: at(18)),
    ];
    for (final batch in [batch1, batch2]) {
      final result = await backend.recordSetLogs(
        clientSessionId: 'f1',
        sets: batch,
      );
      expect(
        result.results.map((r) => r.outcome),
        everyElement(SetLogOutcome.created),
      );
    }
    final replay = await startF1();
    expect(replay.created, isFalse);
    expect(replay.sessionId, f1.sessionId);
    for (final batch in [batch1, batch2]) {
      final result = await backend.recordSetLogs(
        clientSessionId: 'f1',
        sets: batch,
      );
      expect(
        result.results.map((r) => r.outcome),
        everyElement(SetLogOutcome.unchanged),
      );
    }
    Future<CompleteWorkoutResult> completeF1() => backend.completeWorkout(
      clientSessionId: 'f1',
      finishedAt: at(25),
      activeDurationSeconds: 1320,
    );
    final c1 = await completeF1();
    expect(c1.enrollment, isNull);
    expect(c1.alreadyCompleted, isFalse);
    expect(c1.finishedLocalDate, '2026-10-22');
    // Server: {"total_reps":37,"skipped_sets":1,"completed_sets":4,
    // "total_volume_kg":220,"total_duration_seconds":45}.
    expect(c1.totals.completedSets, 4);
    expect(c1.totals.skippedSets, 1);
    expect(c1.totals.totalReps, 37);
    expect(c1.totals.totalVolumeKg, 220);
    expect(c1.totals.totalDurationSeconds, 45);
    final c1Replay = await completeF1();
    expect(c1Replay.alreadyCompleted, isTrue);
    expect(c1Replay.totals.totalReps, 37);
    final f1Row = await backend.fetchSessionByClientId('f1');
    expect(f1Row!.status, WorkoutSessionStatus.completed);
    expect(f1Row.enrollmentId, isNull);

    // A Premium listing, never seen: ENTITLEMENT_REQUIRED, key "premium".
    try {
      await backend.startFreeWorkout(
        clientSessionId: 'premium-unseen',
        workoutReleaseId: premium,
        startedAt: at(26),
      );
      fail('expected ENTITLEMENT_REQUIRED');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.entitlementRequired);
      expect(failure.details['entitlement_key'], 'premium');
    }

    // Cross-kind conflict, both directions, resolved as the app does.
    await backend.startFreeWorkout(
      clientSessionId: 'f2',
      workoutReleaseId: freeB,
      startedAt: at(30),
    );
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: 'enr-1',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    Future<StartWorkoutResult> startP1() => backend.startWorkout(
      clientSessionId: 'p1',
      enrollmentId: enrollment.enrollmentId,
      programDayId: dayOne,
      startedAt: at(36),
    );
    try {
      await startP1();
      fail('expected SESSION_ACTIVE_EXISTS');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.sessionActiveExists);
      expect(failure.details['client_session_id'], 'f2');
    }
    final f2Row = await backend.fetchSessionByClientId('f2');
    expect(f2Row!.status, WorkoutSessionStatus.active);
    expect(f2Row.isFree, isTrue);
    await backend.abandonWorkout(clientSessionId: 'f2', finishedAt: at(35));
    final p1 = await startP1();
    expect(p1.created, isTrue);
    try {
      await backend.startFreeWorkout(
        clientSessionId: 'f3',
        workoutReleaseId: freeA,
        startedAt: at(45),
      );
      fail('expected SESSION_ACTIVE_EXISTS');
    } on AzmFailure catch (failure) {
      expect(failure.code, AzmErrorCode.sessionActiveExists);
      expect(failure.details['client_session_id'], 'p1');
    }
    final p1Row = await backend.fetchSessionByClientId('p1');
    expect(p1Row!.status, WorkoutSessionStatus.active);
    expect(p1Row.isFree, isFalse);
    await backend.recordSetLogs(
      clientSessionId: 'p1',
      sets: <SetLogInput>[
        set(
          'p1-1',
          p1.exercises.first.sessionExerciseId,
          1,
          reps: 10,
          performedAt: at(38),
        ),
      ],
    );
    final cp1 = await backend.completeWorkout(
      clientSessionId: 'p1',
      finishedAt: at(42),
      activeDurationSeconds: 300,
    );
    expect(cp1.enrollment, isNotNull);
    expect(cp1.totals.completedSets, 1);
    expect(cp1.totals.totalReps, 10);
    final f3 = await backend.startFreeWorkout(
      clientSessionId: 'f3',
      workoutReleaseId: freeA,
      startedAt: at(45),
    );
    expect(f3.created, isTrue);
    await backend.recordSetLogs(
      clientSessionId: 'f3',
      sets: <SetLogInput>[
        set(
          'f3-1',
          f3.exercises.first.sessionExerciseId,
          1,
          durationSeconds: 60,
          performedAt: at(47),
        ),
      ],
    );
    final cf3 = await backend.completeWorkout(
      clientSessionId: 'f3',
      finishedAt: at(50),
      activeDurationSeconds: 240,
    );
    expect(cf3.enrollment, isNull);
    expect(cf3.totals.completedSets, 1);
    expect(cf3.totals.totalDurationSeconds, 60);

    // History: both kinds, newest first, as the server returned them.
    final history = await backend.fetchSessionHistory();
    expect(
      history
          .map(
            (h) =>
                '${h.isFree ? 'free' : 'programme'} ${h.status.name} '
                '${h.finishedLocalDate}',
          )
          .toList(),
      <String>[
        'free completed 2026-10-22',
        'programme completed 2026-10-22',
        'free abandoned null',
        'free completed 2026-10-22',
      ],
    );

    // The four read models.
    final totals = await backend.fetchMetricsTotals();
    expect(totals.sessionsCompleted, 3);
    expect(totals.sessionsAbandoned, 1);
    expect(totals.activeDurationSeconds, 1860);
    expect(totals.totalReps, 47);
    expect(totals.totalVolumeKg, 220);
    expect(totals.setsCompleted, 6);
    expect(totals.setsSkipped, 1);
    final weekly = await backend.fetchMetricsWeeklyGoal();
    expect(weekly!.weeklyGoalTarget, 3);
    expect(weekly.weekStart, '2026-10-19');
    expect(weekly.weekEnd, '2026-10-25');
    expect(weekly.completedDaysThisWeek, 1);
    final progress = await backend.fetchMetricsProgramProgress();
    expect(progress, hasLength(1));
    expect(progress.single.enrollmentStatus, EnrollmentStatus.active);
    expect(progress.single.startedOn, '2026-10-22');
    expect(progress.single.programTotalDays, 2);
    expect(progress.single.completedDays, 1);
    final streak = await backend.fetchCurrentStreak();
    expect(streak.streakDays, 1);
    expect(streak.asOfDate, '2026-10-22');
    expect(streak.completedToday, isTrue);
  });

  test(
    'step 5: a release retired, or a workout unlisted, during the offline '
    'window still lands; a new start is refused (rolled-back.sql S1)',
    () async {
      backend.retireFreeWorkoutRelease(freeA, at: now);
      final offline = await backend.startFreeWorkout(
        clientSessionId: 'offline-a',
        workoutReleaseId: freeA,
        startedAt: now.subtract(const Duration(hours: 2)),
      );
      expect(offline.created, isTrue);
      expect(offline.enrollmentId, isNull);
      await backend.recordSetLogs(
        clientSessionId: 'offline-a',
        sets: <SetLogInput>[
          set(
            'offline-a-1',
            offline.exercises.first.sessionExerciseId,
            1,
            reps: 12,
            performedAt: now.subtract(const Duration(minutes: 115)),
          ),
        ],
      );
      final done = await backend.completeWorkout(
        clientSessionId: 'offline-a',
        finishedAt: now.subtract(const Duration(minutes: 100)),
        activeDurationSeconds: 900,
      );
      expect(done.status, WorkoutSessionStatus.completed);
      expect(done.totals.completedSets, 1);
      expect(done.totals.totalReps, 12);
      try {
        await backend.startFreeWorkout(
          clientSessionId: 'new-a',
          workoutReleaseId: freeA,
          startedAt: now,
        );
        fail('expected RELEASE_NOT_AVAILABLE');
      } on AzmFailure catch (failure) {
        expect(failure.code, AzmErrorCode.releaseNotAvailable);
        expect(failure.details['reason'], 'not_published');
      }

      backend.unlistFreeWorkout(freeB, at: now);
      final unlisted = await backend.startFreeWorkout(
        clientSessionId: 'offline-b',
        workoutReleaseId: freeB,
        startedAt: now.subtract(const Duration(minutes: 90)),
      );
      expect(unlisted.created, isTrue);
      await backend.abandonWorkout(
        clientSessionId: 'offline-b',
        finishedAt: now.subtract(const Duration(minutes: 80)),
      );
      try {
        await backend.startFreeWorkout(
          clientSessionId: 'new-b',
          workoutReleaseId: freeB,
          startedAt: now,
        );
        fail('expected RELEASE_NOT_AVAILABLE');
      } on AzmFailure catch (failure) {
        expect(failure.code, AzmErrorCode.releaseNotAvailable);
        expect(failure.details['reason'], 'not_listed');
      }
    },
  );

  test(
    'FW2a-D02: a seen id replays after the grant lapses and its sets and '
    'completion land; an unseen start is judged now (rolled-back.sql S2)',
    () async {
      backend.premiumGrants = <PremiumGrant>[
        PremiumGrant(
          sourceType: 'manual_admin',
          sourceReference: 'fw3',
          validFrom: now.subtract(const Duration(days: 3)),
        ),
      ];
      final seen = await backend.startFreeWorkout(
        clientSessionId: 'premium-seen',
        workoutReleaseId: premium,
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      expect(seen.created, isTrue);

      backend.premiumGrants = <PremiumGrant>[];
      final replay = await backend.startFreeWorkout(
        clientSessionId: 'premium-seen',
        workoutReleaseId: premium,
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      expect(replay.created, isFalse);
      expect(replay.status, WorkoutSessionStatus.active);
      await backend.recordSetLogs(
        clientSessionId: 'premium-seen',
        sets: <SetLogInput>[
          set(
            'premium-seen-1',
            seen.exercises.first.sessionExerciseId,
            1,
            reps: 8,
            performedAt: now.subtract(const Duration(minutes: 20)),
          ),
        ],
      );
      final done = await backend.completeWorkout(
        clientSessionId: 'premium-seen',
        finishedAt: now.subtract(const Duration(minutes: 5)),
        activeDurationSeconds: 1200,
      );
      expect(done.status, WorkoutSessionStatus.completed);
      expect(done.totals.completedSets, 1);

      await expectLater(
        backend.startFreeWorkout(
          clientSessionId: 'premium-unseen',
          workoutReleaseId: premium,
          startedAt: now.subtract(const Duration(minutes: 20)),
        ),
        failsWith(AzmErrorCode.entitlementRequired),
      );
    },
  );
}
