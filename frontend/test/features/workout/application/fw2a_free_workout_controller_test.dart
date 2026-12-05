import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// FW2a (RFC-0003 §4.3): the player's free path on mocks. Both start paths,
/// both replay paths, a restart, the cross-kind conflict, the final
/// refusals and the nullable decoders.
void main() {
  late WorkoutHarness h;
  final freeId = FreeWorkoutFixtures.fullBodyAReleaseId;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> startFree({String? releaseId}) async {
    await h.controller.startFree(
      release: await h.release(releaseId ?? freeId),
      contentLocale: 'en',
    );
  }

  /// Skips every remaining set and rest, as a user tapping through would.
  Future<void> skipToTheEnd() async {
    while (h.workout!.isRunning) {
      if (h.workout!.currentStep!.isRest) {
        h.controller.skipRest();
      } else {
        await h.controller.skipSet();
      }
    }
    await h.settle();
  }

  group('start paths', () {
    test('a free start is usable before the server answers and syncs '
        'through start_free_workout with no enrolment', () async {
      await startFree();
      final before = h.workout!;
      expect(before.session.isFree, isTrue);
      expect(before.session.enrollmentId, isNull);
      expect(before.session.programDayId, isNull);
      expect(before.phase, WorkoutPhase.activeWork);
      expect(h.store.isEmpty, isFalse, reason: 'persisted before the RPC');

      await h.controller.flush();
      final after = h.workout!;
      expect(after.session.startSynced, isTrue);
      expect(after.plan.hasSnapshot, isTrue);
      expect(after.syncState, WorkoutSyncState.synced);

      final server = await h.backend.fetchSessionByClientId(
        after.clientSessionId,
      );
      expect(server!.isFree, isTrue);
      expect(server.enrollmentId, isNull);
      expect(server.status, WorkoutSessionStatus.active);
    });

    test('a programme start is unchanged and still replays through '
        'start_workout', () async {
      await h.startDayTwo();
      await h.controller.flush();
      final workout = h.workout!;
      expect(workout.session.isFree, isFalse);
      final server = await h.backend.fetchSessionByClientId(
        workout.clientSessionId,
      );
      expect(server!.isFree, isFalse);
      expect(server.planDayId, Fixture.dayTwo);
    });

    test('a completed free workout reports no enrolment and no programme '
        'completion', () async {
      await startFree();
      await h.controller.flush();
      await h.controller.logSet(reps: 10);
      await skipToTheEnd();
      final done = h.workout!;
      expect(done.phase, WorkoutPhase.completed);
      expect(done.isSynced, isTrue);
      expect(done.session.completionResult!.enrollment, isNull);
      expect(done.programCompleted, isFalse);
    });

    test('D-033 still applies: zero completed sets end as abandoned', () async {
      await startFree();
      await h.controller.flush();
      await skipToTheEnd();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      final server = await h.backend.fetchSessionByClientId(
        h.workout!.clientSessionId,
      );
      expect(server!.status, WorkoutSessionStatus.abandoned);
    });
  });

  group('replay paths', () {
    test('an offline free start is kept, the player runs, and the retry '
        'replays start_free_workout on the same client id', () async {
      h.backend.failNextWithKind(
        MockOperation.startFreeWorkout,
        AzmErrorKind.network,
      );
      await startFree();
      await h.settle();
      expect(h.workout!.isOffline, isTrue);
      expect(h.workout!.startRefused, isFalse);
      expect(h.workout!.session.startSynced, isFalse);
      final clientSessionId = h.workout!.clientSessionId;

      await h.controller.logSet(reps: 10);
      await h.controller.retrySync();
      final synced = h.workout!;
      expect(synced.clientSessionId, clientSessionId);
      expect(synced.session.startSynced, isTrue);
      expect(synced.syncState, WorkoutSyncState.synced);
      expect(synced.session.pendingSetLogs, isEmpty);
    });

    test('a free workout survives a kill mid-workout: restored paused, '
        'replayed through start_free_workout, and completed', () async {
      h.backend.failNextWithKind(
        MockOperation.startFreeWorkout,
        AzmErrorKind.network,
      );
      await startFree();
      await h.settle();
      await h.controller.logSet(reps: 12);
      await h.settle();
      final clientSessionId = h.workout!.clientSessionId;
      h.dispose(); // `am force-stop`: nothing in memory survives.

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      final restored = restarted.workout!;
      expect(restored.resumedFromStorage, isTrue);
      expect(restored.phase, WorkoutPhase.paused);
      expect(restored.session.isFree, isTrue);
      expect(restored.clientSessionId, clientSessionId);

      await restarted.settle();
      expect(restarted.workout!.session.startSynced, isTrue);
      final server = await restarted.backend.fetchSessionByClientId(
        clientSessionId,
      );
      expect(server!.isFree, isTrue);

      restarted.controller.resume();
      while (restarted.workout!.isRunning) {
        if (restarted.workout!.currentStep!.isRest) {
          restarted.controller.skipRest();
        } else {
          await restarted.controller.skipSet();
        }
      }
      await restarted.settle();
      expect(restarted.workout!.phase, WorkoutPhase.completed);
      expect(restarted.workout!.isSynced, isTrue);
    });

    test('a pre-RFC stored document (string enrolment and day) still '
        'restores and replays through start_workout', () async {
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.startDayTwo();
      await h.settle();
      final stored = (await h.store.load())!.toJson();
      expect(stored['schema_version'], 1);
      expect(stored['enrollment_id'], isA<String>());
      expect(stored['program_day_id'], Fixture.dayTwo);
      h.dispose();

      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      await restarted.controller.restore();
      expect(restarted.workout!.session.isFree, isFalse);
      await restarted.settle();
      expect(restarted.workout!.session.startSynced, isTrue);
      final server = await restarted.backend.fetchSessionByClientId(
        restarted.workout!.clientSessionId,
      );
      expect(server!.planDayId, Fixture.dayTwo);
    });

    test('SESSION_NOT_ACTIVE converges a free session through the read by '
        'client id', () async {
      await startFree();
      await h.controller.flush();
      h.backend.closeSessionElsewhere(
        h.workout!.clientSessionId,
        status: WorkoutSessionStatus.completed,
      );
      await h.controller.logSet(reps: 10);
      await h.settle();
      final converged = h.workout!;
      expect(converged.phase, WorkoutPhase.completed);
      expect(converged.session.closedByServer, isTrue);
      expect(converged.syncState, WorkoutSyncState.synced);
    });
  });

  group('SESSION_ACTIVE_EXISTS across kinds', () {
    test('a free start blocked by an open programme session ends that one '
        'and replays', () async {
      final enrollment = await h.enroll();
      await h.backend.startWorkout(
        clientSessionId: 'other-programme',
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );
      await startFree();
      await h.settle();
      expect(h.workout!.conflictingClientSessionId, 'other-programme');
      expect(h.workout!.startRefused, isFalse);

      await h.controller.resolveConflictByAbandoningOther();
      expect(h.workout!.conflictingClientSessionId, isNull);
      expect(h.workout!.session.startSynced, isTrue);
      final other = await h.backend.fetchSessionByClientId('other-programme');
      expect(other!.status, WorkoutSessionStatus.abandoned);
    });

    test('a programme start blocked by a stale free session closes it at '
        'its 24-hour cap, read back by client id', () async {
      final staleStart = h.clock.now().subtract(const Duration(hours: 30));
      await h.backend.startFreeWorkout(
        clientSessionId: 'stale-free',
        workoutReleaseId: freeId,
        startedAt: staleStart,
      );
      await h.startDayTwo();
      await h.settle();
      expect(h.workout!.conflictingClientSessionId, 'stale-free');

      await h.controller.resolveConflictByAbandoningOther();
      expect(h.workout!.session.startSynced, isTrue);
      final other = await h.backend.fetchSessionByClientId('stale-free');
      expect(other!.status, WorkoutSessionStatus.abandoned);
      expect(other.finishedAt, staleStart.add(const Duration(hours: 24)));
    });
  });

  group('final refusals (S15-D05)', () {
    test(
      'RELEASE_NOT_AVAILABLE: a retirement after an offline start lets '
      'it land; one before it refuses for good and offers the discard',
      () async {
        h.backend.failNextWithKind(
          MockOperation.startFreeWorkout,
          AzmErrorKind.network,
        );
        await startFree();
        await h.settle();
        final startedAt = h.workout!.session.startedAt;

        h.backend.retireFreeWorkoutRelease(freeId, at: startedAt);
        await h.controller.retrySync();
        expect(h.workout!.failure!.code, AzmErrorCode.releaseNotAvailable);
        expect(h.workout!.startRefused, isTrue);

        await h.controller.discardRefusedStart();
        expect(h.workout, isNull);
        expect(h.store.isEmpty, isTrue);
      },
    );

    test('an offline start before a retirement still lands', () async {
      h.backend.failNextWithKind(
        MockOperation.startFreeWorkout,
        AzmErrorKind.network,
      );
      await startFree();
      await h.settle();
      h.backend.retireFreeWorkoutRelease(
        freeId,
        at: h.workout!.session.startedAt.add(const Duration(minutes: 1)),
      );
      await h.controller.retrySync();
      expect(h.workout!.session.startSynced, isTrue);
      expect(h.workout!.startRefused, isFalse);
    });

    test('ENTITLEMENT_REQUIRED: a Premium free workout whose grant lapsed '
        'before the replay is refused for good', () async {
      final now = h.clock.now();
      h.backend.premiumGrants = <PremiumGrant>[
        PremiumGrant(
          sourceType: 'promotion',
          sourceReference: 'founders-v1:test',
          validFrom: now.subtract(const Duration(days: 1)),
          validUntil: now.add(const Duration(days: 1)),
        ),
      ];
      h.backend.failNextWithKind(
        MockOperation.startFreeWorkout,
        AzmErrorKind.network,
      );
      await startFree(releaseId: FreeWorkoutFixtures.premiumReleaseId);
      await h.settle();
      h.backend.premiumGrants = <PremiumGrant>[];

      await h.controller.retrySync();
      expect(h.workout!.failure!.code, AzmErrorCode.entitlementRequired);
      expect(h.workout!.startRefused, isTrue);
    });
  });

  group('nullable decoders', () {
    test('StartWorkoutResult decodes a free start', () {
      final result = StartWorkoutResult.fromJson(<String, dynamic>{
        'session_id': 's',
        'client_session_id': 'c',
        'enrollment_id': null,
        'program_day_id': null,
        'workout_release_id': 'r',
        'status': 'active',
        'started_at': '2026-10-22T09:00:00+00:00',
        'created': true,
        'exercises': <Object>[],
      });
      expect(result.enrollmentId, isNull);
      expect(result.programDayId, isNull);
      expect(result.toJson()['enrollment_id'], isNull);
    });

    test('CompleteWorkoutResult decodes "enrollment": null and an object', () {
      Map<String, dynamic> json(Object? enrollment) => <String, dynamic>{
        'session_id': 's',
        'client_session_id': 'c',
        'status': 'completed',
        'started_at': '2026-10-22T09:00:00+00:00',
        'finished_at': '2026-10-22T09:20:00+00:00',
        'finished_local_date': '2026-10-22',
        'active_duration_seconds': 900,
        'already_completed': false,
        'totals': <String, dynamic>{
          'completed_sets': 1,
          'skipped_sets': 0,
          'total_reps': 10,
          'total_volume_kg': 0,
          'total_duration_seconds': 0,
        },
        'enrollment': enrollment,
      };
      expect(CompleteWorkoutResult.fromJson(json(null)).enrollment, isNull);
      final programme = CompleteWorkoutResult.fromJson(
        json(<String, dynamic>{'enrollment_id': 'e', 'status': 'active'}),
      );
      expect(programme.enrollment!.enrollmentId, 'e');
    });

    test('the stored document round-trips a free session with both keys '
        'null and no schema bump', () async {
      await startFree();
      final json = (await h.store.load())!.toJson();
      expect(json['schema_version'], LocalWorkoutSession.schemaVersion);
      expect(json.containsKey('enrollment_id'), isTrue);
      expect(json['enrollment_id'], isNull);
      expect(json['program_day_id'], isNull);
      final decoded = LocalWorkoutSession.fromJson(json);
      expect(decoded.isFree, isTrue);
      expect(decoded.workoutReleaseId, freeId);
    });

    test('WorkoutSessionSummary decodes the read by client id of either '
        'kind', () {
      final free = WorkoutSessionSummary.fromJson(<String, dynamic>{
        'id': 's',
        'client_session_id': 'c',
        'enrollment_id': null,
        'program_day_id': null,
        'workout_release_id': 'r',
        'status': 'active',
        'started_at': '2026-10-22T09:00:00+00:00',
        'finished_at': null,
        'finished_local_date': null,
      });
      expect(free.isFree, isTrue);
      expect(free.planDayId, isNull);
    });
  });
}
