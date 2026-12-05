import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// PRG1 on the mock: rpc-workout-runtime 1.6.0's `abandon_workout` verdict,
/// `complete_workout`'s `SESSION_EMPTY` and `SESSION_NOT_ACTIVE` on a
/// partial session, `resume_workout`, and the History embeds of
/// data-access 1.9.0 (RFC-0010 §C.1–§C.4).
void main() {
  final now = DateTime.utc(2026, 10, 22, 9);
  final free = FreeWorkoutFixtures.fullBodyAReleaseId;
  late MockBackend backend;
  var sets = 0;

  setUp(() {
    backend = MockBackend(clock: () => now.add(const Duration(minutes: 30)))
      ..refuseEmptyCompletions = true;
    sets = 0;
  });

  Future<StartWorkoutResult> startFree(String clientSessionId) =>
      backend.startFreeWorkout(
        clientSessionId: clientSessionId,
        workoutReleaseId: free,
        startedAt: now,
      );

  Future<void> logSet(
    String clientSessionId,
    SessionExerciseSnapshot row, {
    SetCompletionState state = SetCompletionState.completed,
    int setNumber = 1,
  }) async {
    sets++;
    await backend.recordSetLogs(
      clientSessionId: clientSessionId,
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: 'set-$sets-0000-4000-8000-000000000000',
          sessionExerciseId: row.sessionExerciseId,
          setNumber: setNumber,
          completionState: state,
          performedAt: now.add(Duration(minutes: sets)),
          reps: state == SetCompletionState.completed ? 10 : null,
        ),
      ],
    );
  }

  Matcher failsWith(AzmErrorCode code, [String? reason]) => throwsA(
    isA<AzmFailure>()
        .having((failure) => failure.code, 'code', code)
        .having(
          (failure) => failure.details['reason'],
          'reason',
          reason ?? anything,
        ),
  );

  /// A free session quit after two exercises with a completed set.
  Future<StartWorkoutResult> partialSession(String id) async {
    final start = await startFree(id);
    final ordered = <SessionExerciseSnapshot>[...start.exercises]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    await logSet(id, ordered[0]);
    await logSet(id, ordered[1], state: SetCompletionState.skipped);
    await logSet(id, ordered[1], setNumber: 2);
    final verdict = await backend.abandonWorkout(
      clientSessionId: id,
      finishedAt: now.add(const Duration(minutes: 12)),
      activeDurationSeconds: 540,
    );
    expect(verdict.status, WorkoutSessionStatus.partial);
    return start;
  }

  group('abandon_workout decides (1.6.0)', () {
    test('a completed set makes it partial, with its day, time and '
        'progress', () async {
      final start = await partialSession('quit-1');
      final verdict = await backend.abandonWorkout(
        clientSessionId: 'quit-1',
        finishedAt: now.add(const Duration(minutes: 20)),
        activeDurationSeconds: 1,
      );
      // A replay returns the stored row, whatever it sends.
      expect(verdict.alreadyAbandoned, isTrue);
      expect(verdict.status, WorkoutSessionStatus.partial);
      expect(verdict.activeDurationSeconds, 540);
      expect(verdict.finishedLocalDate, '2026-10-22');
      expect(verdict.progress!.done, 2);
      expect(verdict.progress!.total, start.exercises.length);
      expect(
        verdict.progress!.percent,
        SessionProgress.percentOf(2, start.exercises.length),
      );
      expect(backend.lastAbandonActiveDurationSeconds, 1);
    });

    test('no completed set (none, or skipped only) stays abandoned', () async {
      final start = await startFree('quit-2');
      await logSet(
        'quit-2',
        start.exercises.first,
        state: SetCompletionState.skipped,
      );
      final verdict = await backend.abandonWorkout(
        clientSessionId: 'quit-2',
        finishedAt: now.add(const Duration(minutes: 2)),
        activeDurationSeconds: 60,
      );
      expect(verdict.status, WorkoutSessionStatus.abandoned);
      expect(verdict.finishedLocalDate, isNull);
      expect(verdict.activeDurationSeconds, isNull);
      expect(verdict.progress!.done, 1);
    });

    test('a partial active time is bounded like a completion', () async {
      final start = await startFree('quit-3');
      await logSet('quit-3', start.exercises.first);
      await expectLater(
        backend.abandonWorkout(
          clientSessionId: 'quit-3',
          finishedAt: now.add(const Duration(minutes: 1)),
          activeDurationSeconds: 3600,
        ),
        failsWith(AzmErrorCode.sessionDurationInvalid),
      );
    });

    test('the deprecated null form stores the elapsed time', () async {
      final start = await startFree('quit-4');
      await logSet('quit-4', start.exercises.first);
      final verdict = await backend.abandonWorkout(
        clientSessionId: 'quit-4',
        finishedAt: now.add(const Duration(minutes: 3)),
      );
      expect(verdict.activeDurationSeconds, 180);
    });
  });

  group('complete_workout (1.6.0)', () {
    test('off by default for the fixtures written before 1.6.0', () async {
      final legacy = MockBackend(
        clock: () => now.add(const Duration(minutes: 30)),
      );
      await legacy.startFreeWorkout(
        clientSessionId: 'legacy',
        workoutReleaseId: free,
        startedAt: now,
      );
      final done = await legacy.completeWorkout(
        clientSessionId: 'legacy',
        finishedAt: now.add(const Duration(minutes: 5)),
        activeDurationSeconds: 60,
      );
      expect(done.status, WorkoutSessionStatus.completed);
    });

    test('no completed set is SESSION_EMPTY and the session stays '
        'active', () async {
      final start = await startFree('done-1');
      await logSet(
        'done-1',
        start.exercises.first,
        state: SetCompletionState.skipped,
      );
      await expectLater(
        backend.completeWorkout(
          clientSessionId: 'done-1',
          finishedAt: now.add(const Duration(minutes: 5)),
          activeDurationSeconds: 60,
        ),
        failsWith(AzmErrorCode.sessionEmpty),
      );
      final row = await backend.fetchSessionByClientId('done-1');
      expect(row!.status, WorkoutSessionStatus.active);
      final verdict = await backend.abandonWorkout(
        clientSessionId: 'done-1',
        finishedAt: now.add(const Duration(minutes: 5)),
        activeDurationSeconds: 60,
      );
      expect(verdict.status, WorkoutSessionStatus.abandoned);
    });

    test('a partial session is not active', () async {
      await partialSession('done-2');
      await expectLater(
        backend.completeWorkout(
          clientSessionId: 'done-2',
          finishedAt: now.add(const Duration(minutes: 20)),
          activeDurationSeconds: 60,
        ),
        failsWith(AzmErrorCode.sessionNotActive),
      );
    });
  });

  group('resume_workout (1.6.0)', () {
    test('copies the snapshot, starts after the done exercises and '
        'replays', () async {
      final source = await partialSession('src-1');
      final resumed = await backend.resumeWorkout(
        clientSessionId: 'res-1',
        sourceClientSessionId: 'src-1',
        startedAt: now.add(const Duration(minutes: 25)),
      );
      expect(resumed.created, isTrue);
      expect(resumed.status, WorkoutSessionStatus.active);
      expect(resumed.workoutReleaseId, free);
      expect(resumed.enrollmentId, isNull);
      expect(resumed.resume!.sourceSessionId, source.sessionId);
      expect(resumed.resume!.nextSortOrder, 3);
      expect(resumed.resume!.done, 2);
      expect(
        resumed.exercises.map((row) => row.sortOrder),
        source.exercises.map((row) => row.sortOrder),
      );
      expect(
        resumed.exercises.map((row) => row.sessionExerciseId).toSet(),
        isNot(contains(source.exercises.first.sessionExerciseId)),
      );

      final replay = await backend.resumeWorkout(
        clientSessionId: 'res-1',
        sourceClientSessionId: 'src-1',
        startedAt: now.add(const Duration(minutes: 26)),
      );
      expect(replay.created, isFalse);
      expect(replay.sessionId, resumed.sessionId);
    });

    test('one resumption per partial session', () async {
      await partialSession('src-2');
      await backend.resumeWorkout(
        clientSessionId: 'res-2',
        sourceClientSessionId: 'src-2',
        startedAt: now.add(const Duration(minutes: 25)),
      );
      await backend.abandonWorkout(
        clientSessionId: 'res-2',
        finishedAt: now.add(const Duration(minutes: 26)),
        activeDurationSeconds: 30,
      );
      await expectLater(
        backend.resumeWorkout(
          clientSessionId: 'res-3',
          sourceClientSessionId: 'src-2',
          startedAt: now.add(const Duration(minutes: 27)),
        ),
        failsWith(AzmErrorCode.sessionNotResumable, 'already_resumed'),
      );
    });

    test('a source that is not partial, another source, an unknown '
        'one', () async {
      final start = await startFree('src-3');
      await expectLater(
        backend.resumeWorkout(
          clientSessionId: 'res-4',
          sourceClientSessionId: 'src-3',
          startedAt: now.add(const Duration(minutes: 25)),
        ),
        failsWith(AzmErrorCode.sessionNotResumable, 'not_partial'),
      );
      await logSet('src-3', start.exercises.first);
      await backend.abandonWorkout(
        clientSessionId: 'src-3',
        finishedAt: now.add(const Duration(minutes: 5)),
        activeDurationSeconds: 60,
      );
      await partialSession('src-4');
      await backend.resumeWorkout(
        clientSessionId: 'res-5',
        sourceClientSessionId: 'src-3',
        startedAt: now.add(const Duration(minutes: 25)),
      );
      await expectLater(
        backend.resumeWorkout(
          clientSessionId: 'res-5',
          sourceClientSessionId: 'src-4',
          startedAt: now.add(const Duration(minutes: 25)),
        ),
        failsWith(AzmErrorCode.idempotencyPayloadMismatch),
      );
      await expectLater(
        backend.resumeWorkout(
          clientSessionId: 'res-6',
          sourceClientSessionId: 'nope',
          startedAt: now.add(const Duration(minutes: 25)),
        ),
        failsWith(AzmErrorCode.sessionNotFound),
      );
    });

    test('History embeds the progress and the resumption', () async {
      await partialSession('src-5');
      var history = await backend.fetchSessionHistory();
      var source = history.singleWhere((s) => s.clientSessionId == 'src-5');
      expect(source.isPartial, isTrue);
      expect(source.finishedLocalDate, '2026-10-22');
      expect(source.activeDurationSeconds, 540);
      expect(source.progress!.done, 2);
      expect(source.canContinue, isTrue);

      await backend.resumeWorkout(
        clientSessionId: 'res-7',
        sourceClientSessionId: 'src-5',
        startedAt: now.add(const Duration(minutes: 25)),
      );
      history = await backend.fetchSessionHistory();
      source = history.singleWhere((s) => s.clientSessionId == 'src-5');
      final resumption = history.singleWhere(
        (s) => s.clientSessionId == 'res-7',
      );
      expect(source.canContinue, isFalse);
      expect(source.resumedBy!.single.id, resumption.id);
      expect(resumption.resumesSessionId, source.id);
      expect(resumption.resumeFromSortOrder, 3);
      // The source's two exercises count as done in the resumption.
      expect(resumption.progress!.done, 2);
    });
  });
}
