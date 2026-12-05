import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// PRG1 (RFC-0010 §C.3–§C.5, rpc-workout-runtime 1.6.0) on the controller:
/// the quit sends the measured active seconds and keeps the server's
/// verdict, `SESSION_EMPTY` replays the end as an abandon, Continue from
/// History opens a resumption at its next exercise, and the sign-out clears
/// RX2's past choices (PF1-F01).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  /// Plays the current step as the user would: a rest is skipped, a timed
  /// set runs out, a counted set is logged.
  Future<void> step() async {
    final current = h.workout!.currentStep!;
    if (current.isRest) {
      h.controller.skipRest();
    } else if (current.isTimed) {
      h.tick(Duration(seconds: current.durationSeconds!));
    } else {
      h.tick(const Duration(seconds: 20));
      await h.controller.logSet(reps: 10);
    }
  }

  /// Plays every remaining step, so the workout ends on its own.
  Future<void> runToEnd() async {
    var guard = 0;
    while (h.workout!.isRunning && guard++ < 80) {
      await step();
    }
  }

  /// A free workout quit after its first exercise's sets were completed.
  Future<WorkoutSessionSummary> partialFreeSession() async {
    await h.controller.startFree(
      release: await h.release(FreeWorkoutFixtures.fullBodyAReleaseId),
      contentLocale: 'en',
    );
    await h.settle();
    var guard = 0;
    while (h.workout!.currentExercise!.sortOrder == 1 && guard++ < 50) {
      await step();
    }
    await h.controller.abandon();
    await h.settle();
    final history = await h.backend.fetchSessionHistory();
    final source = history.firstWhere(
      (s) => s.clientSessionId == h.workout!.clientSessionId,
    );
    await h.controller.dismiss();
    return source;
  }

  group('the quit verdict (RFC-0010 §C.3)', () {
    test('a quit after a completed set is partial, with the measured '
        'active seconds and the progress', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 45));
      await h.controller.logSet(reps: 10);
      await h.controller.abandon();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      final result = workout.session.abandonResult!;
      expect(result.status, WorkoutSessionStatus.partial);
      expect(result.isPartial, isTrue);
      expect(result.progress, isNotNull);
      expect(
        h.backend.lastAbandonActiveDurationSeconds,
        workout.session.pendingCompletion!.activeDurationSeconds,
      );
      expect(h.backend.lastAbandonActiveDurationSeconds, 45);
      expect(result.activeDurationSeconds, 45);
    });

    test('a quit with no completed set is abandoned and not saved', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 10));
      await h.controller.skipSet();
      await h.controller.abandon();
      final result = h.workout!.session.abandonResult!;
      expect(result.status, WorkoutSessionStatus.abandoned);
      expect(result.isPartial, isFalse);
    });

    test('a stored partial verdict survives a restart', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 30));
      await h.controller.logSet(reps: 10);
      await h.controller.abandon();
      final again = WorkoutHarness.restarted(h);
      addTearDown(again.dispose);
      await again.controller.restore();
      expect(
        again.workout!.session.abandonResult!.status,
        WorkoutSessionStatus.partial,
      );
    });
  });

  group('SESSION_EMPTY (D-057)', () {
    test('a completion the server finds empty is replayed as an abandon '
        'with the same instant and time', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 30));
      await h.controller.logSet(reps: 10);
      h.backend.failNext(
        MockOperation.completeWorkout,
        AzmErrorCode.sessionEmpty,
      );
      await runToEnd();
      await h.settle();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      expect(workout.syncState, WorkoutSyncState.synced);
      expect(workout.session.pendingCompletion!.kind, CompletionKind.abandon);
      expect(workout.session.abandonResult, isNotNull);
      expect(workout.asksQuitReason, isTrue);
      final stored = await h.store.load();
      expect(stored!.pendingCompletion!.kind, CompletionKind.abandon);
    });

    test('offline after SESSION_EMPTY, the abandon is what replays', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 30));
      await h.controller.logSet(reps: 10);
      h.backend
        ..failNext(MockOperation.completeWorkout, AzmErrorCode.sessionEmpty)
        ..failNextWithKind(MockOperation.abandonWorkout, AzmErrorKind.network);
      await runToEnd();
      await h.settle();
      expect(h.workout!.syncState, WorkoutSyncState.syncFailed);
      expect(
        h.workout!.session.pendingCompletion!.kind,
        CompletionKind.abandon,
      );
      await h.controller.retrySync();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      expect(h.workout!.syncState, WorkoutSyncState.synced);
    });
  });

  group('Continue from History (RFC-0010 §C.4, §C.5)', () {
    test('opens the resumption at the next exercise, already synced, with '
        'the earlier exercises done', () async {
      final source = await partialFreeSession();
      expect(source.canContinue, isTrue);
      final tick = h.container.read(enrollmentRefreshTickProvider);

      await h.controller.resumePartial(source: source, contentLocale: 'en');
      final workout = h.workout!;
      expect(workout.isRunning, isTrue);
      expect(workout.session.startSynced, isTrue);
      expect(workout.session.sessionId, isNotNull);
      expect(workout.currentExercise!.sortOrder, 2);
      expect(workout.completedWorkSteps, greaterThan(0));
      expect(workout.plan.exercises.first.exercise, isNotNull);
      expect(h.store.isEmpty, isFalse);
      expect(h.container.read(enrollmentRefreshTickProvider), tick + 1);

      final history = await h.backend.fetchSessionHistory();
      final updated = history.firstWhere((s) => s.id == source.id);
      expect(updated.canContinue, isFalse);
      final resumption = history.firstWhere(
        (s) => s.clientSessionId == workout.clientSessionId,
      );
      expect(resumption.resumesSessionId, source.id);

      // An ordinary session from then on: a set and the end sync to it.
      h.tick(const Duration(seconds: 20));
      await h.controller.logSet(reps: 8);
      await h.controller.abandon();
      expect(h.workout!.session.abandonResult!.isPartial, isTrue);
      expect(
        h.workout!.session.abandonResult!.progress!.done,
        greaterThanOrEqualTo(2),
      );
    });

    test('offline, nothing is stored and the failure is thrown', () async {
      final source = await partialFreeSession();
      h.backend.failNextWithKind(
        MockOperation.resumeWorkout,
        AzmErrorKind.network,
      );
      await expectLater(
        h.controller.resumePartial(source: source, contentLocale: 'en'),
        throwsA(
          isA<AzmFailure>().having((f) => f.kind, 'kind', AzmErrorKind.network),
        ),
      );
      expect(h.workout, isNull);
      expect(h.store.isEmpty, isTrue);

      // The retry replays the same client id: one resumption only.
      await h.controller.resumePartial(source: source, contentLocale: 'en');
      final history = await h.backend.fetchSessionHistory();
      expect(
        history.where((s) => s.resumesSessionId == source.id),
        hasLength(1),
      );
    });

    test('SESSION_NOT_RESUMABLE re-reads History and throws', () async {
      final source = await partialFreeSession();
      final tick = h.container.read(enrollmentRefreshTickProvider);
      h.backend.failNext(
        MockOperation.resumeWorkout,
        AzmErrorCode.sessionNotResumable,
        details: const <String, Object?>{'reason': 'already_resumed'},
      );
      await expectLater(
        h.controller.resumePartial(source: source, contentLocale: 'en'),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.sessionNotResumable,
          ),
        ),
      );
      expect(h.workout, isNull);
      expect(h.container.read(enrollmentRefreshTickProvider), tick + 1);
    });

    test('refused while a workout runs', () async {
      final source = await partialFreeSession();
      await h.startDayTwo();
      await expectLater(
        h.controller.resumePartial(source: source, contentLocale: 'en'),
        throwsStateError,
      );
    });
  });

  group('resumeStepIndex', () {
    test('the first work step of the first exercise at or after the '
        'position', () async {
      final plan = WorkoutPlan.fromRelease(
        await h.release(MockBackend.workoutReleaseTwoId),
      );
      expect(ActiveWorkoutController.resumeStepIndex(plan, 1), 0);
      final second = ActiveWorkoutController.resumeStepIndex(plan, 2);
      expect(plan.steps[second].isWork, isTrue);
      expect(plan.exercises[plan.steps[second].exerciseIndex].sortOrder, 2);
      expect(ActiveWorkoutController.resumeStepIndex(plan, 999), 0);
    });
  });

  test('PF1-F01: the sign-out also clears the past replace choices', () async {
    final history = h.container.read(replaceHistoryControllerProvider.notifier);
    await history.record(plannedExerciseId: 'planned', chosen: 'chosen');
    expect(h.container.read(replaceHistoryControllerProvider), isNotEmpty);
    await h.controller.forgetForSignOut();
    await Future<void>.delayed(Duration.zero);
    expect(h.container.read(replaceHistoryControllerProvider), isEmpty);
    expect(await h.replaceHistoryStore.read(), isEmpty);
  });
}
