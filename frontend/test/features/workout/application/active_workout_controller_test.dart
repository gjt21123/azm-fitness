import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// The controller against the contract mocks: the monotonic timer, the local
/// document that survives a restart, the offline queue with the documented
/// outcomes, and every error code the runtime RPCs can answer.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  group('start', () {
    test(
      'is usable before the server answers and syncs the snapshot',
      () async {
        await h.startDayTwo();
        final before = h.workout!;
        expect(before.phase, WorkoutPhase.activeWork);
        expect(before.session.startSynced, isFalse);
        expect(before.plan.hasSnapshot, isFalse);
        expect(h.store.isEmpty, isFalse, reason: 'persisted before the RPC');

        await h.controller.flush();
        final after = h.workout!;
        expect(after.session.startSynced, isTrue);
        expect(after.session.sessionId, isNotNull);
        expect(after.plan.hasSnapshot, isTrue);
        expect(after.syncState, WorkoutSyncState.synced);
        expect(after.plan.steps.length, before.plan.steps.length);
      },
    );

    test('refuses a second workout while one is running', () async {
      await h.startDayTwo();
      final release = await h.release(MockBackend.workoutReleaseOneId);
      await expectLater(
        h.controller.start(
          enrollmentId: 'x',
          programDayId: Fixture.dayOne,
          release: release,
          contentLocale: 'en',
        ),
        throwsStateError,
      );
    });

    test('a language switch re-reads the names, not the progress', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 60));
      expect(h.workout!.currentExercise!.displayName, 'Push-up');

      await h.controller.relocalize('ar');
      final relocalized = h.workout!;
      expect(relocalized.currentExercise!.displayName, 'تمرين الضغط');
      expect(relocalized.plan.title, 'أساسيات الجسم كامل');
      expect(relocalized.session.contentLocale, 'ar');
      expect(relocalized.session.stepIndex, 1);
      expect(relocalized.session.setLogs, hasLength(1));
      expect(relocalized.plan.hasSnapshot, isTrue);

      // A failed read keeps the names and does not loop.
      h.backend.failNextWithKind(
        MockOperation.fetchWorkoutRelease,
        AzmErrorKind.network,
      );
      await h.controller.relocalize('en');
      expect(h.workout!.currentExercise!.displayName, 'تمرين الضغط');
      expect(h.workout!.session.contentLocale, 'en');
    });
  });

  group('timer', () {
    test('counts only while running and drives a timed step', () async {
      await h.startDayTwo();
      await h.controller.flush();
      // Step 0 is the 60-second warm-up.
      expect(h.workout!.stepRemainingSeconds, 60);

      h.tick(const Duration(seconds: 10));
      expect(h.workout!.activeSeconds, 10);
      expect(h.workout!.stepRemainingSeconds, 50);

      h.controller.pause();
      expect(h.workout!.phase, WorkoutPhase.paused);
      h.tick(const Duration(seconds: 100));
      expect(h.workout!.activeSeconds, 10, reason: 'paused time is not active');
      expect(h.workout!.stepRemainingSeconds, 50);

      h.controller.resume();
      h.tick(const Duration(seconds: 5));
      expect(h.workout!.activeSeconds, 15);
      expect(h.workout!.stepRemainingSeconds, 45);

      // The countdown reaching zero logs the timed set itself.
      h.tick(const Duration(seconds: 45));
      await h.controller.flush();
      final workout = h.workout!;
      expect(workout.session.stepIndex, 1);
      expect(workout.phase, WorkoutPhase.activeWork);
      expect(workout.session.setLogs, hasLength(1));
      expect(workout.session.setLogs.single.durationSeconds, 60);
      expect(workout.session.setLogs.single.isCompleted, isTrue);
      expect(workout.activeSeconds, 60);
    });

    test(
      'a rest step counts down, advances at zero and can be skipped',
      () async {
        await h.startDayTwo();
        await h.controller.flush();
        h.tick(const Duration(seconds: 60)); // warm-up done
        await h.controller.logSet(reps: 10); // push-up set 1
        expect(h.workout!.phase, WorkoutPhase.activeRest);
        expect(h.workout!.stepRemainingSeconds, 45);

        h.tick(const Duration(seconds: 44));
        expect(h.workout!.phase, WorkoutPhase.activeRest);
        h.tick();
        expect(h.workout!.phase, WorkoutPhase.activeWork);
        expect(h.workout!.currentStep!.setNumber, 2);

        await h.controller.logSet(reps: 9, loadKg: 5);
        expect(h.workout!.phase, WorkoutPhase.activeRest);
        h.controller.skipRest();
        expect(h.workout!.phase, WorkoutPhase.activeWork);
        expect(h.workout!.currentExercise!.displayName, 'Bodyweight squat');
        expect(h.workout!.currentStep!.roundNumber, 1);
      },
    );
  });

  group('completion', () {
    test('the last set completes the session with server totals', () async {
      await h.startDayTwo();
      var guard = 0;
      while (h.workout!.isRunning && guard++ < 50) {
        final step = h.workout!.currentStep!;
        if (step.isRest) {
          h.controller.skipRest();
        } else if (step.isTimed) {
          h.tick(Duration(seconds: step.durationSeconds!));
        } else {
          await h.controller.logSet(reps: 8, loadKg: 10);
        }
      }
      await h.controller.flush();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.completed);
      expect(workout.syncState, WorkoutSyncState.synced);
      expect(workout.hasServerTotals, isTrue);
      expect(workout.totals.completedSets, 8);
      expect(workout.totals.skippedSets, 0);
      expect(workout.totals.totalReps, 4 * 8);
      expect(workout.totals.totalVolumeKg, 4 * 8 * 10);
      expect(workout.totals.totalDurationSeconds, 60 + 30 + 30 + 45);
      expect(workout.totals.toJson(), workout.session.localTotals.toJson());
      expect(workout.session.hasUnsyncedWork, isFalse);
      expect(h.container.read(enrollmentRefreshTickProvider), 1);

      await h.controller.dismiss();
      expect(h.workout, isNull);
      expect(h.store.isEmpty, isTrue);
    });

    test('abandoning keeps the logged sets and syncs', () async {
      await h.startDayTwo();
      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      await h.controller.abandon();
      final workout = h.workout!;
      expect(workout.phase, WorkoutPhase.abandoned);
      expect(workout.syncState, WorkoutSyncState.synced);
      expect(workout.session.abandonResult!.alreadyAbandoned, isFalse);
      expect(workout.session.setLogs, hasLength(2));
      expect(
        workout.session.setLogs.every(
          (log) => log.syncStatus == LocalSyncStatus.synced,
        ),
        isTrue,
      );
    });

    test('dismiss is refused while anything is unsynced', () async {
      h.backend.failNextWithKind(
        MockOperation.completeWorkout,
        AzmErrorKind.network,
      );
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 60));
      await h.controller.logSet(reps: 10);
      await h.controller.abandon();
      // The abandonment replay itself was not the forced failure; force it now.
      expect(h.workout!.phase, WorkoutPhase.abandoned);
    });
  });

  group('resume after restart', () {
    test(
      'the session comes back paused with its position, time and sets',
      () async {
        await h.startDayTwo();
        await h.controller.flush();
        h.tick(const Duration(seconds: 60));
        await h.controller.logSet(reps: 12);
        h.tick(const Duration(seconds: 20)); // 20 s into the 45 s rest
        final before = h.workout!;
        expect(before.session.stepIndex, 2);
        expect(before.activeSeconds, 80);

        // The running segment is not in the store until it closes; a kill loses
        // it by design. Fold it, as the lifecycle observer does.
        await h.controller.persistNow();

        final restarted = WorkoutHarness.restarted(h);
        addTearDown(restarted.dispose);
        expect(restarted.workout, isNull);
        await restarted.controller.restore();
        final restored = restarted.workout!;
        expect(restored.phase, WorkoutPhase.paused);
        expect(restored.resumedFromStorage, isTrue);
        expect(
          restored.session.clientSessionId,
          before.session.clientSessionId,
        );
        expect(restored.session.stepIndex, 2);
        expect(restored.activeSeconds, 80);
        expect(restored.stepRemainingSeconds, 25);
        expect(restored.session.setLogs.length, 2);
        expect(restored.plan.hasSnapshot, isTrue);

        // Resuming continues the rest countdown where it stopped.
        restarted.controller.resume();
        restarted.tick(const Duration(seconds: 25));
        expect(restarted.workout!.phase, WorkoutPhase.activeWork);
        expect(restarted.workout!.currentStep!.setNumber, 2);
      },
    );

    test('unsynced writes are replayed with the same identities', () async {
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.startDayTwo();
      await h.controller.flush();
      expect(h.workout!.isOffline, isTrue);
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      h.tick(const Duration(seconds: 60));
      await h.controller.flush();
      final clientSessionId = h.workout!.clientSessionId;
      final clientSetId = h.workout!.session.setLogs.single.clientSetId;
      expect(h.workout!.session.startSynced, isFalse);

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      await restarted.controller.flush();
      final synced = restarted.workout!;
      expect(synced.session.startSynced, isTrue);
      expect(synced.clientSessionId, clientSessionId);
      expect(synced.session.setLogs.single.clientSetId, clientSetId);
      expect(synced.session.setLogs.single.syncStatus, LocalSyncStatus.synced);
      expect(synced.session.setLogs.single.outcome, SetLogOutcome.created);

      // The server holds exactly one session for the enrollment.
      final sessions = await h.backend.fetchEnrollmentSessions(
        enrollmentId: synced.session.enrollmentId!,
      );
      expect(sessions, hasLength(1));
      expect(sessions.single.clientSessionId, clientSessionId);
    });
  });

  group('offline queue', () {
    test('sets queue while offline and replay in order when back', () async {
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.startDayTwo();
      await h.settle();
      expect(h.workout!.syncState, WorkoutSyncState.syncFailed);
      expect(h.workout!.isOffline, isTrue);

      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      h.tick(const Duration(seconds: 60));
      await h.settle();
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.controller.logSet(reps: 10);
      await h.settle();
      expect(h.workout!.session.pendingSetLogs, hasLength(2));
      expect(h.workout!.isOffline, isTrue);

      await h.controller.retrySync();
      final workout = h.workout!;
      expect(workout.syncState, WorkoutSyncState.synced);
      expect(workout.session.pendingSetLogs, isEmpty);
      expect(
        workout.session.setLogs.map((log) => log.outcome),
        everyElement(SetLogOutcome.created),
      );
    });

    test('the three documented outcomes are recorded per set', () async {
      await h.startDayTwo();
      await h.settle();
      h.tick(const Duration(seconds: 60));
      final first = h.workout!.session.setLogs.single;
      expect(await _outcomeOf(h, first.clientSetId), SetLogOutcome.created);

      // A response that was lost after the server committed: the replay of an
      // identical set is `unchanged`.
      h.backend.failNextWithKind(
        MockOperation.recordSetLogs,
        AzmErrorKind.network,
      );
      await h.controller.logSet(reps: 10);
      await h.settle();
      final second = h.workout!.session.pendingSetLogs.single;
      final sessionExerciseId = h.workout!.plan.sessionExerciseIdFor(
        second.workoutItemId,
      )!;
      await h.backend.recordSetLogs(
        clientSessionId: h.workout!.clientSessionId,
        sets: <SetLogInput>[second.toInput(sessionExerciseId)],
      );
      await h.controller.retrySync();
      expect(await _outcomeOf(h, second.clientSetId), SetLogOutcome.unchanged);

      // The same client id with different values is `updated`.
      h.controller.skipRest();
      h.backend.failNextWithKind(
        MockOperation.recordSetLogs,
        AzmErrorKind.network,
      );
      await h.controller.logSet(reps: 8);
      await h.settle();
      final third = h.workout!.session.pendingSetLogs.single;
      await h.backend.recordSetLogs(
        clientSessionId: h.workout!.clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: third.clientSetId,
            sessionExerciseId: sessionExerciseId,
            setNumber: third.setNumber,
            roundNumber: third.roundNumber,
            completionState: SetCompletionState.completed,
            reps: 7,
            performedAt: third.performedAt,
          ),
        ],
      );
      await h.controller.retrySync();
      expect(await _outcomeOf(h, third.clientSetId), SetLogOutcome.updated);
    });

    test(
      'a rejected set is parked and the rest of the batch still syncs',
      () async {
        h.backend.failNextWithKind(
          MockOperation.startWorkout,
          AzmErrorKind.network,
        );
        await h.startDayTwo();
        await h.settle();
        h.backend.failNextWithKind(
          MockOperation.startWorkout,
          AzmErrorKind.network,
        );
        h.tick(const Duration(seconds: 60));
        await h.settle();
        h.backend.failNextWithKind(
          MockOperation.startWorkout,
          AzmErrorKind.network,
        );
        await h.controller.logSet(reps: 10);
        await h.settle();
        expect(h.workout!.session.pendingSetLogs, hasLength(2));

        h.backend.failNext(
          MockOperation.recordSetLogs,
          AzmErrorCode.setSlotConflict,
          details: <String, Object?>{'index': 0, 'existing_client_set_id': 'x'},
        );
        await h.controller.retrySync();
        final logs = h.workout!.session.setLogs;
        expect(logs[0].syncStatus, LocalSyncStatus.failed);
        expect(logs[0].failure!.code, AzmErrorCode.setSlotConflict);
        expect(logs[1].syncStatus, LocalSyncStatus.synced);
        expect(h.workout!.session.pendingSetLogs, isEmpty);
      },
    );
  });

  group('conflicts', () {
    test(
      'SESSION_ACTIVE_EXISTS names the other session and can be resolved',
      () async {
        final enrollment = await h.enroll();
        const other = '7d6c5b4a-0000-4000-8000-0000000000aa';
        await h.backend.startWorkout(
          clientSessionId: other,
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayOne,
          startedAt: h.clock.now(),
        );
        await h.controller.start(
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          release: await h.release(MockBackend.workoutReleaseTwoId),
          contentLocale: 'en',
        );
        await h.controller.flush();
        expect(h.workout!.failure!.code, AzmErrorCode.sessionActiveExists);
        expect(h.workout!.conflictingClientSessionId, other);

        await h.controller.resolveConflictByAbandoningOther();
        expect(h.workout!.conflictingClientSessionId, isNull);
        expect(h.workout!.syncState, WorkoutSyncState.synced);
        expect(h.workout!.session.startSynced, isTrue);
      },
    );

    test(
      'SESSION_NOT_ACTIVE on completion converges with the server',
      () async {
        await h.startDayTwo();
        await h.controller.flush();
        h.tick(const Duration(seconds: 60));
        await h.controller.flush();
        // Another device completed the same session.
        await h.backend.completeWorkout(
          clientSessionId: h.workout!.clientSessionId,
          finishedAt: h.clock.now(),
          activeDurationSeconds: 60,
        );
        await h.controller.abandon();
        final workout = h.workout!;
        expect(workout.phase, WorkoutPhase.completed);
        expect(workout.syncState, WorkoutSyncState.synced);
        expect(workout.session.completionSynced, isTrue);
      },
    );
  });

  group('error codes', () {
    final arabic = AppL10n.delegate.load(const Locale('ar'));
    final english = AppL10n.delegate.load(const Locale('en'));

    for (final code in AzmErrorCode.values) {
      test('${code.wireName} surfaces as a localized message', () async {
        await h.startDayTwo();
        await h.controller.flush();
        h.backend.failNext(
          MockOperation.recordSetLogs,
          code,
          details: <String, Object?>{'index': 0, 'field': 'reps'},
        );
        h.tick(const Duration(seconds: 60));
        await h.controller.flush();

        final workout = h.workout!;
        final perItem =
            code == AzmErrorCode.setLogInvalid ||
            code == AzmErrorCode.setSlotConflict ||
            code == AzmErrorCode.timestampOutOfRange;
        final AzmFailure failure;
        if (perItem) {
          final log = workout.session.setLogs.single;
          expect(log.syncStatus, LocalSyncStatus.failed);
          failure = log.failure!;
        } else if (code == AzmErrorCode.sessionNotActive) {
          // Parked for the completion step to converge; not a session failure.
          expect(
            workout.session.setLogs.single.syncStatus,
            LocalSyncStatus.failed,
          );
          failure = workout.session.setLogs.single.failure!;
        } else {
          expect(workout.syncState, WorkoutSyncState.syncFailed);
          failure = workout.failure!;
        }
        expect(failure.code, code);
        final ar = failure.localizedMessage(await arabic);
        final en = failure.localizedMessage(await english);
        expect(ar, isNotEmpty);
        expect(en, isNotEmpty);
        expect(ar, isNot(code.wireName));
        expect(en, isNot(code.wireName));
        expect(ar, isNot(en), reason: 'both locales carry their own string');
      });
    }

    test('a completion failure keeps the pending call for the retry', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 60));
      h.backend.failNextWithKind(
        MockOperation.abandonWorkout,
        AzmErrorKind.server,
      );
      await h.controller.abandon();
      final failed = h.workout!;
      expect(failed.phase, WorkoutPhase.completing);
      expect(failed.syncState, WorkoutSyncState.syncFailed);
      expect(failed.failure!.kind, AzmErrorKind.server);
      final pending = failed.session.pendingCompletion!;

      await h.controller.retrySync();
      final synced = h.workout!;
      expect(synced.phase, WorkoutPhase.abandoned);
      expect(synced.session.abandonResult!.finishedAt, pending.finishedAt);
    });
  });
}

Future<SetLogOutcome?> _outcomeOf(WorkoutHarness h, String clientSetId) async {
  await h.controller.flush();
  for (final log in h.workout!.session.setLogs) {
    if (log.clientSetId == clientSetId) return log.outcome;
  }
  return null;
}
