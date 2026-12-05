import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/ids/client_ids.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// The S15 recovery rules against the reconciled mocks: the 24-hour cap on
/// closing a session (S14-D07), a stale conflicting session, a session the
/// server closed elsewhere while the user was still training, a start the
/// server refuses for good, and a retired pinned release that keeps serving
/// its enrollment (S14-D06).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  /// Yields to the event loop until [condition] holds or the budget runs out;
  /// the flush a tick started is a chain of awaits, not one future.
  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(Duration.zero);
      final inFlight = h.controller.inFlightFlush;
      if (inFlight != null) await inFlight;
    }
    expect(condition(), isTrue, reason: 'the condition never held');
  }

  group('24-hour cap (S14-D07)', () {
    test(
      'a stale session is abandoned at started_at + 24 h, not now',
      () async {
        await h.startDayTwo();
        await h.controller.flush();
        final startedAt = h.workout!.session.startedAt;
        final cap = startedAt.add(const Duration(hours: 24));

        h.clock.advance(const Duration(hours: 30));
        await h.controller.abandon();

        final w = h.workout!;
        expect(w.phase, WorkoutPhase.abandoned);
        expect(w.syncState, WorkoutSyncState.synced);
        expect(w.session.pendingCompletion!.finishedAt, cap);
        expect(w.session.abandonResult!.finishedAt, cap);
        expect(w.session.abandonResult!.alreadyAbandoned, isFalse);
      },
    );

    test('a stale completion clamps finished_at and the active time', () async {
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        release: await h.release(MockBackend.workoutReleaseOneId),
        contentLocale: 'en',
      );
      await h.controller.flush();
      final startedAt = h.workout!.session.startedAt;

      // The one 60-second warm-up completes itself on the next tick, which
      // completes the session; the device was "away" for 30 hours.
      h.tick(const Duration(hours: 30));
      await until(() => h.workout!.isFinished && h.workout!.isSynced);

      final w = h.workout!;
      final pending = w.session.pendingCompletion!;
      expect(w.phase, WorkoutPhase.completed);
      expect(pending.finishedAt, startedAt.add(const Duration(hours: 24)));
      expect(pending.activeDurationSeconds, 86400);
      expect(w.session.completionResult!.alreadyCompleted, isFalse);
    });

    test('a fresh session still finishes with now', () async {
      await h.startDayTwo();
      await h.controller.flush();
      h.clock.advance(const Duration(minutes: 20));
      await h.controller.abandon();
      expect(h.workout!.session.pendingCompletion!.finishedAt, h.clock.now());
      expect(h.workout!.syncState, WorkoutSyncState.synced);
    });
  });

  group('SESSION_ACTIVE_EXISTS', () {
    test('a stale other session is closed inside its own window', () async {
      final enrollment = await h.enroll();
      final other = ClientIds.newId();
      await h.backend.startWorkout(
        clientSessionId: other,
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now().subtract(const Duration(hours: 30)),
      );

      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
      );
      await h.settle();
      final blocked = h.workout!;
      expect(blocked.conflictingClientSessionId, other);
      expect(blocked.startRefused, isFalse, reason: 'has its own resolution');

      await h.controller.resolveConflictByAbandoningOther();

      final resolved = h.workout!;
      expect(resolved.conflictingClientSessionId, isNull);
      expect(resolved.session.startSynced, isTrue);
      expect(resolved.syncState, WorkoutSyncState.synced);
      final history = await h.backend.fetchEnrollmentSessions(
        enrollmentId: enrollment.enrollmentId,
      );
      final closed = history.firstWhere((s) => s.clientSessionId == other);
      expect(closed.status, WorkoutSessionStatus.abandoned);
      expect(
        closed.finishedAt,
        closed.startedAt.add(const Duration(hours: 24)),
        reason: 'closed at the cap, never with "now"',
      );
    });
  });

  group('session closed elsewhere', () {
    for (final status in <WorkoutSessionStatus>[
      WorkoutSessionStatus.completed,
      WorkoutSessionStatus.abandoned,
    ]) {
      test(
        'a session ${status.name} elsewhere converges mid-workout',
        () async {
          await h.startDayTwo();
          await h.controller.flush();
          final id = h.workout!.clientSessionId;
          h.backend.closeSessionElsewhere(id, status: status);

          // The warm-up completes on the next tick and its set log answers
          // SESSION_NOT_ACTIVE: the player must stop, not keep taking sets.
          h.tick(const Duration(seconds: 60));
          await until(() => h.workout!.isFinished && h.workout!.isSynced);

          final w = h.workout!;
          expect(
            w.phase,
            status == WorkoutSessionStatus.completed
                ? WorkoutPhase.completed
                : WorkoutPhase.abandoned,
          );
          expect(w.session.closedByServer, isTrue);
          expect(w.session.completionSynced, isTrue);
          expect(w.session.pendingCompletion, isNull);
          expect(w.session.setLogs.single.syncStatus, LocalSyncStatus.failed);
          expect(w.session.setLogs.single.failureCode, 'SESSION_NOT_ACTIVE');
          expect(w.session.hasUnsyncedWork, isFalse);

          // The converged state survives a restart as-is.
          final again = WorkoutHarness.restarted(h);
          await again.controller.restore();
          expect(again.workout!.phase, w.phase);
          expect(again.workout!.session.closedByServer, isTrue);
          again.dispose();
        },
      );
    }
  });

  group('refused start', () {
    test('a start refused for good is reported and can be discarded', () async {
      final enrollment = await h.enroll();
      h.backend.abandonEnrollmentElsewhere(enrollment.enrollmentId);
      final tickBefore = h.container.read(enrollmentRefreshTickProvider);

      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayTwo,
        release: await h.release(MockBackend.workoutReleaseTwoId),
        contentLocale: 'en',
      );
      await h.settle();

      final w = h.workout!;
      expect(w.syncState, WorkoutSyncState.syncFailed);
      expect(w.failure!.code, AzmErrorCode.enrollmentNotActive);
      expect(w.startRefused, isTrue);
      expect(
        h.container.read(enrollmentRefreshTickProvider),
        tickBefore + 1,
        reason: 'Home re-reads the enrollment the refusal invalidated',
      );

      await h.controller.discardRefusedStart();
      expect(h.workout, isNull);
      expect(h.store.isEmpty, isTrue);
      expect(h.container.read(enrollmentRefreshTickProvider), tickBefore + 2);
    });

    test('a transport failure is not a refusal', () async {
      h.backend.failNextWithKind(
        MockOperation.startWorkout,
        AzmErrorKind.network,
      );
      await h.startDayTwo();
      await h.settle();
      expect(h.workout!.isOffline, isTrue);
      expect(h.workout!.startRefused, isFalse);
      await h.controller.discardRefusedStart();
      expect(h.workout, isNotNull, reason: 'only a refused start is dropped');
    });
  });

  group('retired pinned release (S14-D06)', () {
    test('the enrollment keeps resolving and starting workouts', () async {
      final enrollment = await h.enroll();
      h.backend.retireProgramRelease(MockBackend.knownProgramReleaseId);

      final view = await h.backend.fetchActiveEnrollment(locale: 'en');
      expect(view!.id, enrollment.enrollmentId);
      expect(view.release.isRetired, isTrue);

      final listed = await h.backend.fetchPublishedProgramReleases(
        locale: 'en',
      );
      expect(
        listed.map((release) => release.id),
        isNot(contains(MockBackend.knownProgramReleaseId)),
        reason: 'a retired release is never listed for browsing',
      );

      await expectLater(
        h.backend.enrollInProgram(
          clientEnrollmentId: ClientIds.newId(),
          programReleaseId: MockBackend.knownProgramReleaseId,
        ),
        throwsA(
          isA<AzmFailure>().having(
            (failure) => failure.code,
            'code',
            AzmErrorCode.releaseNotAvailable,
          ),
        ),
        reason: 'retirement blocks new enrollments only',
      );

      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        release: await h.release(MockBackend.workoutReleaseOneId),
        contentLocale: 'en',
      );
      await h.settle();
      expect(h.workout!.session.startSynced, isTrue);
      expect(h.workout!.syncState, WorkoutSyncState.synced);
    });
  });
}
