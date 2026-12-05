import 'dart:convert';

import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// FB2a, RFC-0004 §B.4, §D.1, §D.2: the answer lives in the stored document
/// as `pendingFeedback`, is sent only after the closing call, never blocks
/// or delays the completion sync, survives a restart, and a
/// `FEEDBACK_INVALID` drops it for good.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  final feedbackInvalid = AzmFailure.code(
    AzmErrorCode.feedbackInvalid,
    details: const <String, Object?>{'field': 'feel'},
  );

  Future<void> startDayOne(WorkoutHarness harness) async {
    final enrollment = await harness.enroll();
    await harness.controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      release: await harness.release(MockBackend.workoutReleaseOneId),
      contentLocale: 'en',
    );
    await harness.settle();
  }

  /// Day 1 is one timed set: logging it completes the workout.
  Future<void> completeDayOne(WorkoutHarness harness) async {
    await startDayOne(harness);
    h.clock.advance(const Duration(seconds: 60));
    await harness.controller.logSet(durationSeconds: 60);
    await harness.settle();
  }

  group('how did it feel', () {
    test('is asked at once and sent after complete_workout', () async {
      await completeDayOne(h);
      expect(h.workout!.phase, WorkoutPhase.completed);
      expect(h.workout!.asksFeel, isTrue);
      expect(h.backend.feedbackWrites, isEmpty);

      await h.controller.rateFeel(SessionFeel.tooHard);
      await h.settle();

      expect(h.backend.feedbackWrites, <Map<String, String?>>[
        <String, String?>{
          'session_id': h.workout!.session.sessionId,
          'feel': 'too_hard',
        },
      ]);
      expect(h.workout!.session.pendingFeedback, isNull);
      expect(h.workout!.session.feedback?.feel, SessionFeel.tooHard);
      expect(h.workout!.syncState, WorkoutSyncState.synced);
    });

    test(
      'offline: the answer waits behind the completion and never blocks it',
      () async {
        await startDayOne(h);
        h.backend.failNextWithKind(
          MockOperation.completeWorkout,
          AzmErrorKind.network,
        );
        await h.controller.logSet(durationSeconds: 60);
        await h.settle();
        final pending = h.workout!;
        expect(pending.phase, WorkoutPhase.completing);
        expect(pending.asksFeel, isTrue, reason: 'no wait for the sync');

        // Still offline: the replay the answer triggers fails again.
        h.backend.failNextWithKind(
          MockOperation.completeWorkout,
          AzmErrorKind.network,
        );
        await h.controller.rateFeel(SessionFeel.justRight);
        await h.settle();
        expect(h.backend.feedbackWrites, isEmpty, reason: 'after closing');
        expect(h.workout!.session.pendingFeedback?.feel, SessionFeel.justRight);
        expect(h.workout!.session.hasUnsyncedWork, isTrue);

        await h.controller.retrySync();
        expect(h.workout!.phase, WorkoutPhase.completed);
        expect(h.backend.feedbackWrites.single['feel'], 'just_right');
        expect(h.workout!.session.pendingFeedback, isNull);
      },
    );

    test(
      'a network failure keeps the answer silently for the next replay',
      () async {
        await completeDayOne(h);
        h.backend.failNextWithKind(
          MockOperation.upsertSessionFeedback,
          AzmErrorKind.network,
        );
        await h.controller.rateFeel(SessionFeel.tooEasy);
        await h.settle();
        expect(h.workout!.session.pendingFeedback?.feel, SessionFeel.tooEasy);
        expect(h.workout!.syncState, WorkoutSyncState.synced);
        expect(h.workout!.failure, isNull, reason: 'no feedback sync state');

        await h.controller.flush();
        expect(h.backend.feedbackWrites, hasLength(2));
        expect(h.workout!.session.pendingFeedback, isNull);
      },
    );

    test('FEEDBACK_INVALID drops the answer and never retries it', () async {
      await completeDayOne(h);
      h.backend.failNextWith(
        MockOperation.upsertSessionFeedback,
        feedbackInvalid,
      );
      await h.controller.rateFeel(SessionFeel.tooHard);
      await h.settle();
      expect(h.backend.feedbackWrites, hasLength(1));
      expect(h.workout!.session.pendingFeedback, isNull);
      expect(h.workout!.failure, isNull);

      await h.controller.flush();
      expect(h.backend.feedbackWrites, hasLength(1), reason: 'never retried');
    });

    test('a changed answer overwrites: the last write wins', () async {
      await completeDayOne(h);
      await h.controller.rateFeel(SessionFeel.tooHard);
      await h.settle();
      await h.controller.rateFeel(SessionFeel.justRight);
      await h.settle();
      expect(h.backend.feedbackWrites.map((write) => write['feel']), <String>[
        'too_hard',
        'just_right',
      ]);
      final rows = await h.backend.fetchSessionFeedback();
      expect(rows.single.feel, 'just_right');
    });

    test('skip sends nothing and is remembered', () async {
      await completeDayOne(h);
      await h.controller.skipFeel();
      await h.controller.flush();
      expect(h.backend.feedbackWrites, isEmpty);
      final restarted = WorkoutHarness.restarted(h);
      await restarted.controller.restore();
      expect(restarted.workout!.session.feelSkipped, isTrue);
      restarted.dispose();
    });

    test('is not asked on an abandoned session', () async {
      await startDayOne(h);
      await h.controller.abandon();
      await h.settle();
      expect(h.workout!.asksFeel, isFalse);
      await h.controller.rateFeel(SessionFeel.tooEasy);
      expect(h.workout!.session.pendingFeedback, isNull);
    });
  });

  group('restart', () {
    test(
      'pendingFeedback survives a kill and replays after the closing call',
      () async {
        await startDayOne(h);
        h.backend.failNextWithKind(
          MockOperation.completeWorkout,
          AzmErrorKind.network,
        );
        await h.controller.logSet(durationSeconds: 60);
        await h.settle();
        // Still offline: the replay the answer triggers fails again.
        h.backend.failNextWithKind(
          MockOperation.completeWorkout,
          AzmErrorKind.network,
        );
        await h.controller.rateFeel(SessionFeel.tooEasy);
        await h.settle();
        // The process dies here; the document stays in the store.

        final restarted = WorkoutHarness.restarted(h);
        await restarted.controller.restore();
        expect(
          restarted.workout!.session.pendingFeedback?.feel,
          SessionFeel.tooEasy,
        );
        await restarted.settle();
        expect(restarted.workout!.phase, WorkoutPhase.completed);
        expect(restarted.backend.feedbackWrites.single['feel'], 'too_easy');
        expect(restarted.workout!.session.pendingFeedback, isNull);
        restarted.dispose();
      },
    );

    test(
      'a document written before FB2a still restores, asking nothing',
      () async {
        await startDayOne(h);
        await h.controller.abandon();
        await h.settle();
        final stored = (await h.store.load())!.toJson()
          ..remove('feedback')
          ..remove('pending_feedback')
          ..remove('feel_skipped')
          ..remove('quit_reason_asked')
          ..remove('carried_feedback')
          ..remove('dismissed');
        await h.store.save(
          LocalWorkoutSession.fromJson(
            jsonDecode(jsonEncode(stored)) as Map<String, dynamic>,
          ),
        );
        final restarted = WorkoutHarness.restarted(h);
        await restarted.controller.restore();
        final workout = restarted.workout!;
        expect(workout.phase, WorkoutPhase.abandoned);
        expect(workout.session.feedback, isNull);
        expect(workout.session.pendingFeedback, isNull);
        expect(workout.asksQuitReason, isFalse, reason: 'never asked late');
        restarted.dispose();
      },
    );

    test('leaving the summary with feedback pending keeps the document until '
        'it is delivered', () async {
      await completeDayOne(h);
      h.backend.failNextWithKind(
        MockOperation.upsertSessionFeedback,
        AzmErrorKind.network,
      );
      await h.controller.rateFeel(SessionFeel.tooHard);
      await h.settle();
      h.backend.failNextWithKind(
        MockOperation.upsertSessionFeedback,
        AzmErrorKind.network,
      );
      await h.controller.dismiss();
      await h.controller.parkedDelivery;
      expect(h.workout, isNull);
      final parked = await h.store.load();
      expect(parked?.dismissed, isTrue);
      expect(parked?.carriedFeedback.single.answer.feel, SessionFeel.tooHard);

      final restarted = WorkoutHarness.restarted(h);
      await restarted.controller.restore();
      expect(restarted.workout, isNull, reason: 'never shown again');
      await restarted.controller.parkedDelivery;
      expect(restarted.backend.feedbackWrites.last['feel'], 'too_hard');
      expect(restarted.store.isEmpty, isTrue);
      restarted.dispose();
    });

    test(
      'a new workout carries the answer of the summary it replaced',
      () async {
        await completeDayOne(h);
        h.backend.failNextWithKind(
          MockOperation.upsertSessionFeedback,
          AzmErrorKind.network,
        );
        await h.controller.rateFeel(SessionFeel.tooEasy);
        await h.settle();
        final firstSessionId = h.workout!.session.sessionId;
        h.backend.failNextWithKind(
          MockOperation.upsertSessionFeedback,
          AzmErrorKind.network,
        );
        await h.controller.dismiss();
        await h.controller.parkedDelivery;

        await h.controller.start(
          enrollmentId:
              h.workout?.session.enrollmentId ??
              (await h.backend.fetchActiveEnrollment(locale: 'en'))!.id,
          programDayId: Fixture.dayTwo,
          release: await h.release(MockBackend.workoutReleaseTwoId),
          contentLocale: 'en',
        );
        await h.settle();
        expect(h.workout!.session.carriedFeedback, isEmpty, reason: 'sent');
        expect(h.backend.feedbackWrites.last, <String, String?>{
          'session_id': firstSessionId,
          'feel': 'too_easy',
        });
      },
    );
  });

  group('quit reason', () {
    test('End workout with a reason sends it after abandon_workout', () async {
      await startDayOne(h);
      await h.controller.abandon(quitReason: SessionQuitReason.noTime);
      await h.settle();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      expect(h.backend.feedbackWrites.single, <String, String?>{
        'session_id': h.workout!.session.sessionId,
        'quit_reason': 'no_time',
      });
      expect(h.workout!.asksQuitReason, isFalse);
    });

    test('skip, dismiss and pain send nothing', () async {
      await startDayOne(h);
      await h.controller.abandon();
      await h.settle();
      await h.controller.flush();
      expect(h.backend.feedbackWrites, isEmpty);
      expect(h.workout!.session.quitReasonAsked, isTrue);
    });

    test('offline: the abandon proceeds and the reason waits', () async {
      await startDayOne(h);
      h.backend.failNextWithKind(
        MockOperation.abandonWorkout,
        AzmErrorKind.network,
      );
      await h.controller.abandon(quitReason: SessionQuitReason.tooHard);
      await h.settle();
      expect(h.backend.feedbackWrites, isEmpty);
      expect(
        h.workout!.session.pendingFeedback?.quitReason,
        SessionQuitReason.tooHard,
      );
      await h.controller.retrySync();
      expect(h.backend.feedbackWrites.single['quit_reason'], 'too_hard');
    });

    test('a zero-set end (D-033) asks once on the summary', () async {
      await startDayOne(h);
      await h.controller.skipSet();
      await h.settle();
      expect(h.workout!.phase, WorkoutPhase.abandoned);
      expect(h.workout!.asksQuitReason, isTrue);
      await h.controller.recordQuitReason(SessionQuitReason.dontKnowHow);
      await h.settle();
      expect(h.workout!.asksQuitReason, isFalse);
      expect(h.backend.feedbackWrites.single['quit_reason'], 'dont_know_how');
    });
  });
}
