import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/content_section.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Proves the mock reproduces the ordered behaviour of every RPC in
/// `contracts/backend/rpc-program-enrollment.v1.md` and
/// `contracts/backend/rpc-workout-runtime.v1.md`, and that every code in
/// `error-codes.v1.md` can be produced.
void main() {
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const clientSessionId = '7d6c5b4a-0000-4000-8000-000000000012';
  const otherClientId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f11';
  const dayOne = 'd1000000-0000-4000-8000-000000000001';
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';

  late MockBackend backend;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 9, 2, 18, 40);
    backend = MockBackend(clock: () => now);
  });

  Future<EnrollInProgramResult> enroll() => backend.enrollInProgram(
    clientEnrollmentId: clientEnrollmentId,
    programReleaseId: MockBackend.knownProgramReleaseId,
  );

  Future<StartWorkoutResult> start({
    String day = dayOne,
    String? client,
  }) async {
    final enrollment = await enroll();
    return backend.startWorkout(
      clientSessionId: client ?? clientSessionId,
      enrollmentId: enrollment.enrollmentId,
      programDayId: day,
      startedAt: now,
    );
  }

  AzmErrorCode? codeOf(Object error) => error is AzmFailure ? error.code : null;

  group('data access', () {
    test('the profile is the contract fixture', () async {
      final profile = await backend.fetchProfile();
      expect(profile!.displayName, 'Sara');
      expect(profile.isOnboarded, isTrue);
    });

    test('the catalog answers both locales from the same ids', () async {
      final arabic = await backend.fetchExerciseReleases(
        const CatalogQuery(locale: 'ar'),
      );
      final english = await backend.fetchExerciseReleases(
        const CatalogQuery(locale: 'en'),
      );

      expect(
        arabic.releases.map((r) => r.id),
        english.releases.map((r) => r.id),
      );
      expect(arabic.releases.first.displayName, 'سكوات بوزن الجسم');
      expect(english.releases.first.displayName, 'Bodyweight squat');
      expect(arabic.total, english.total);
    });

    test('paging past the end is an empty page, not an error', () async {
      final page = await backend.fetchExerciseReleases(
        const CatalogQuery(locale: 'ar', offset: 50),
      );
      expect(page.releases, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.total, 2, reason: 'the total counts matches, not the page');
    });

    test('a page above the contract cap of 50 is a client bug', () async {
      await expectLater(
        backend.fetchExerciseReleases(
          const CatalogQuery(locale: 'ar', limit: 51),
        ),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.invalidArgument,
          ),
        ),
      );
    });

    test('no active enrollment reads as null, not as an error', () async {
      expect(await backend.fetchActiveEnrollment(locale: 'ar'), isNull);
      await enroll();
      expect(await backend.fetchActiveEnrollment(locale: 'ar'), isNotNull);
    });
  });

  group('enroll_in_program', () {
    test('a first enrollment returns created = true', () async {
      final result = await enroll();
      expect(result.created, isTrue);
      expect(result.status, EnrollmentStatus.active);
      expect(result.clientEnrollmentId, clientEnrollmentId);
    });

    test('replaying the same client id returns created = false', () async {
      final first = await enroll();
      final replay = await enroll();

      expect(replay.created, isFalse);
      expect(replay.enrollmentId, first.enrollmentId);
    });

    test(
      'the same client id with another release is a payload mismatch',
      () async {
        await enroll();
        await expectLater(
          backend.enrollInProgram(
            clientEnrollmentId: clientEnrollmentId,
            programReleaseId: MockBackend.gatedProgramReleaseId,
          ),
          throwsA(
            predicate<Object>(
              (e) => codeOf(e) == AzmErrorCode.idempotencyPayloadMismatch,
            ),
          ),
        );
      },
    );

    test('onboarding must be complete first', () async {
      backend.setOnboarded(false);
      await expectLater(
        enroll(),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.onboardingIncomplete)
              .having((f) => f.details['missing'], 'missing', isNotNull),
        ),
      );
    });

    test('a retired or unknown release is not available', () async {
      await expectLater(
        backend.enrollInProgram(
          clientEnrollmentId: clientEnrollmentId,
          programReleaseId: MockBackend.retiredProgramReleaseId,
        ),
        throwsA(
          predicate<Object>(
            (e) => codeOf(e) == AzmErrorCode.releaseNotAvailable,
          ),
        ),
      );
    });

    test('a gated release requires an entitlement', () async {
      await expectLater(
        backend.enrollInProgram(
          clientEnrollmentId: clientEnrollmentId,
          programReleaseId: MockBackend.gatedProgramReleaseId,
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.entitlementRequired)
              .having(
                (f) => f.details['entitlement_key'],
                'entitlement_key',
                isNotNull,
              ),
        ),
      );
    });

    test('a second active enrollment conflicts and names the first', () async {
      final first = await enroll();
      await expectLater(
        backend.enrollInProgram(
          clientEnrollmentId: otherClientId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        ),
        throwsA(
          isA<AzmFailure>()
              .having(
                (f) => f.code,
                'code',
                AzmErrorCode.enrollmentActiveExists,
              )
              .having(
                (f) => f.details['active_enrollment_id'],
                'active_enrollment_id',
                first.enrollmentId,
              ),
        ),
      );
    });
  });

  group('leave_program', () {
    test('an unknown enrollment is not found', () async {
      await expectLater(
        backend.leaveProgram(
          enrollmentId: 'b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c60',
        ),
        throwsA(
          predicate<Object>(
            (e) => codeOf(e) == AzmErrorCode.enrollmentNotFound,
          ),
        ),
      );
    });

    test('leaving twice is idempotent', () async {
      final enrollment = await enroll();
      final first = await backend.leaveProgram(
        enrollmentId: enrollment.enrollmentId,
      );
      final second = await backend.leaveProgram(
        enrollmentId: enrollment.enrollmentId,
      );

      expect(first.alreadyAbandoned, isFalse);
      expect(first.abandonedAt, isNotNull);
      expect(second.alreadyAbandoned, isTrue);
      expect(second.abandonedAt, first.abandonedAt);
    });

    test('an active session blocks leaving and names the session', () async {
      final session = await start();
      await expectLater(
        backend.leaveProgram(enrollmentId: session.enrollmentId!),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.sessionActiveExists)
              .having(
                (f) => f.details['client_session_id'],
                'client_session_id',
                clientSessionId,
              ),
        ),
      );
    });
  });

  group('start_workout', () {
    test('a first start returns the snapshot with created = true', () async {
      final result = await start();
      expect(result.created, isTrue);
      expect(result.status, WorkoutSessionStatus.active);
      expect(result.exercises, hasLength(1));
      expect(result.exercises.single.prescription.snapshotVersion, 1);
    });

    test('replaying the same client id returns created = false', () async {
      final first = await start();
      final replay = await backend.startWorkout(
        clientSessionId: clientSessionId,
        enrollmentId: first.enrollmentId!,
        programDayId: dayOne,
        startedAt: now,
      );

      expect(replay.created, isFalse);
      expect(replay.sessionId, first.sessionId);
    });

    test('the same client id on another day is a payload mismatch', () async {
      final first = await start();
      await expectLater(
        backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: first.enrollmentId!,
          programDayId: dayTwo,
          startedAt: now,
        ),
        throwsA(
          predicate<Object>(
            (e) => codeOf(e) == AzmErrorCode.idempotencyPayloadMismatch,
          ),
        ),
      );
    });

    test('an abandoned enrollment is not active', () async {
      final enrollment = await enroll();
      await backend.leaveProgram(enrollmentId: enrollment.enrollmentId);

      await expectLater(
        backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: enrollment.enrollmentId,
          programDayId: dayOne,
          startedAt: now,
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.enrollmentNotActive)
              .having((f) => f.details['status'], 'status', 'abandoned'),
        ),
      );
    });

    test('a day outside the pinned release is not found', () async {
      final enrollment = await enroll();
      await expectLater(
        backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: enrollment.enrollmentId,
          programDayId: 'd1000000-0000-4000-8000-000000000009',
          startedAt: now,
        ),
        throwsA(
          predicate<Object>(
            (e) => codeOf(e) == AzmErrorCode.programDayNotFound,
          ),
        ),
      );
    });

    test('a second active session conflicts', () async {
      final first = await start();
      await expectLater(
        backend.startWorkout(
          clientSessionId: '7d6c5b4a-0000-4000-8000-000000000013',
          enrollmentId: first.enrollmentId!,
          programDayId: dayTwo,
          startedAt: now,
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.sessionActiveExists)
              .having(
                (f) => f.details['session_id'],
                'session_id',
                first.sessionId,
              ),
        ),
      );
    });

    test('a start outside the window is rejected at both ends', () async {
      final enrollment = await enroll();

      for (final startedAt in <DateTime>[
        now.subtract(const Duration(days: 15)),
        now.add(const Duration(minutes: 6)),
      ]) {
        await expectLater(
          backend.startWorkout(
            clientSessionId: '7d6c5b4a-0000-4000-8000-00000000001a',
            enrollmentId: enrollment.enrollmentId,
            programDayId: dayOne,
            startedAt: startedAt,
          ),
          throwsA(
            predicate<Object>(
              (e) => codeOf(e) == AzmErrorCode.timestampOutOfRange,
            ),
          ),
        );
      }
    });

    test('more than 50 substitutions is too large', () async {
      final enrollment = await enroll();
      await expectLater(
        backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: enrollment.enrollmentId,
          programDayId: dayOne,
          startedAt: now,
          substitutions: List<WorkoutSubstitution>.generate(
            51,
            (_) => const WorkoutSubstitution(
              workoutItemId: 'c1000000-0000-4000-8000-000000000031',
              exerciseId: '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11',
            ),
          ),
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.payloadTooLarge)
              .having((f) => f.details['limit'], 'limit', 50),
        ),
      );
    });

    test('a substitution outside the item alternatives is invalid', () async {
      final enrollment = await enroll();
      await expectLater(
        backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: enrollment.enrollmentId,
          programDayId: dayOne,
          startedAt: now,
          substitutions: const <WorkoutSubstitution>[
            WorkoutSubstitution(
              workoutItemId: 'c1000000-0000-4000-8000-000000000031',
              exerciseId: '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e99',
            ),
          ],
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.substitutionInvalid)
              .having((f) => f.details['index'], 'index', 0),
        ),
      );
    });

    test('a valid substitution is reflected in the snapshot', () async {
      final enrollment = await enroll();
      final result = await backend.startWorkout(
        clientSessionId: clientSessionId,
        enrollmentId: enrollment.enrollmentId,
        programDayId: dayOne,
        startedAt: now,
        substitutions: const <WorkoutSubstitution>[
          WorkoutSubstitution(
            workoutItemId: 'c1000000-0000-4000-8000-000000000031',
            exerciseId: '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11',
            reason: 'equipment_unavailable',
          ),
        ],
      );

      final exercise = result.exercises.single;
      expect(exercise.isSubstituted, isTrue);
      expect(exercise.substitutionReason, 'equipment_unavailable');
      expect(
        exercise.prescribedExerciseReleaseId,
        isNot(exercise.exerciseReleaseId),
      );
      // SF2c: the effective release is the alternative's published release,
      // not the exercise id the payload names (rpc-workout-runtime step 8).
      expect(
        exercise.exerciseReleaseId,
        '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02',
      );
    });
  });

  group('record_set_logs', () {
    SetLogInput setLog({
      String clientSetId = '8a000000-0000-4000-8000-000000000041',
      required String sessionExerciseId,
      int setNumber = 1,
      int? reps = 10,
      SetCompletionState state = SetCompletionState.completed,
      num? loadKg,
      num? rpe,
    }) {
      return SetLogInput(
        clientSetId: clientSetId,
        sessionExerciseId: sessionExerciseId,
        setNumber: setNumber,
        completionState: state,
        reps: reps,
        loadKg: loadKg,
        rpe: rpe,
        performedAt: now,
      );
    }

    test(
      'created, unchanged and updated outcomes follow the contract',
      () async {
        final session = await start();
        final exerciseId = session.exercises.single.sessionExerciseId;

        final created = await backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[setLog(sessionExerciseId: exerciseId)],
        );
        expect(created.results.single.outcome, SetLogOutcome.created);
        expect(created.sessionId, session.sessionId);

        final unchanged = await backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[setLog(sessionExerciseId: exerciseId)],
        );
        expect(unchanged.results.single.outcome, SetLogOutcome.unchanged);

        final updated = await backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[setLog(sessionExerciseId: exerciseId, reps: 12)],
        );
        expect(updated.results.single.outcome, SetLogOutcome.updated);
      },
    );

    test('an unknown session is not found', () async {
      await start();
      await expectLater(
        backend.recordSetLogs(
          clientSessionId: '7d6c5b4a-0000-4000-8000-0000000000ff',
          sets: <SetLogInput>[
            setLog(sessionExerciseId: 'f1000000-0000-4000-8000-000000000021'),
          ],
        ),
        throwsA(
          predicate<Object>((e) => codeOf(e) == AzmErrorCode.sessionNotFound),
        ),
      );
    });

    test('an empty or oversized batch is too large', () async {
      final session = await start();
      final exerciseId = session.exercises.single.sessionExerciseId;

      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: const <SetLogInput>[],
        ),
        throwsA(
          predicate<Object>((e) => codeOf(e) == AzmErrorCode.payloadTooLarge),
        ),
      );

      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: List<SetLogInput>.generate(
            201,
            (index) => setLog(
              clientSetId: '8a000000-0000-4000-8000-0000000${(1000 + index)}',
              sessionExerciseId: exerciseId,
              setNumber: (index % 99) + 1,
            ),
          ),
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.payloadTooLarge)
              .having((f) => f.details['limit'], 'limit', 200),
        ),
      );
    });

    test(
      'field rules are enforced with the offending index and field',
      () async {
        final session = await start();
        final exerciseId = session.exercises.single.sessionExerciseId;

        final cases = <String, SetLogInput>{
          'session_exercise_id': setLog(
            sessionExerciseId: 'f1000000-0000-4000-8000-0000000000ff',
          ),
          'set_number': setLog(sessionExerciseId: exerciseId, setNumber: 100),
          'reps': setLog(sessionExerciseId: exerciseId, reps: 1001),
          'load_kg': setLog(sessionExerciseId: exerciseId, loadKg: 1001),
          'rpe': setLog(sessionExerciseId: exerciseId, rpe: 7.3),
        };

        for (final entry in cases.entries) {
          await expectLater(
            backend.recordSetLogs(
              clientSessionId: clientSessionId,
              sets: <SetLogInput>[entry.value],
            ),
            throwsA(
              isA<AzmFailure>()
                  .having((f) => f.code, 'code', AzmErrorCode.setLogInvalid)
                  .having((f) => f.details['field'], 'field', entry.key)
                  .having((f) => f.details['index'], 'index', 0),
            ),
            reason: 'expected ${entry.key} to be rejected',
          );
        }
      },
    );

    test('a completed set with no value at all is invalid', () async {
      final session = await start();
      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            setLog(
              sessionExerciseId: session.exercises.single.sessionExerciseId,
              reps: null,
            ),
          ],
        ),
        throwsA(
          predicate<Object>((e) => codeOf(e) == AzmErrorCode.setLogInvalid),
        ),
      );
    });

    test('a skipped set needs no value', () async {
      final session = await start();
      final result = await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          setLog(
            sessionExerciseId: session.exercises.single.sessionExerciseId,
            reps: null,
            state: SetCompletionState.skipped,
          ),
        ],
      );
      expect(result.results.single.outcome, SetLogOutcome.created);
    });

    test('another client id in the same slot conflicts', () async {
      final session = await start();
      final exerciseId = session.exercises.single.sessionExerciseId;

      await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[setLog(sessionExerciseId: exerciseId)],
      );

      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            setLog(
              clientSetId: '8a000000-0000-4000-8000-000000000042',
              sessionExerciseId: exerciseId,
            ),
          ],
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.setSlotConflict)
              .having(
                (f) => f.details['existing_client_set_id'],
                'existing',
                '8a000000-0000-4000-8000-000000000041',
              ),
        ),
      );
    });

    test('a performed_at outside the set window is rejected', () async {
      final session = await start();
      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            SetLogInput(
              clientSetId: '8a000000-0000-4000-8000-000000000041',
              sessionExerciseId: session.exercises.single.sessionExerciseId,
              setNumber: 1,
              completionState: SetCompletionState.completed,
              reps: 10,
              performedAt: now.subtract(const Duration(minutes: 30)),
            ),
          ],
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.timestampOutOfRange)
              .having((f) => f.details['field'], 'field', 'performed_at'),
        ),
      );
    });

    test('an invalid item aborts the whole batch', () async {
      final session = await start();
      final exerciseId = session.exercises.single.sessionExerciseId;

      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            setLog(sessionExerciseId: exerciseId),
            setLog(
              clientSetId: '8a000000-0000-4000-8000-000000000042',
              sessionExerciseId: exerciseId,
              setNumber: 100,
            ),
          ],
        ),
        throwsA(
          isA<AzmFailure>().having((f) => f.details['index'], 'index', 1),
        ),
      );

      // Nothing from the rejected batch was stored, so the first item is still
      // `created` on the next attempt.
      final retry = await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[setLog(sessionExerciseId: exerciseId)],
      );
      expect(retry.results.single.outcome, SetLogOutcome.created);
    });
  });

  group('complete_workout', () {
    test('totals are computed from completed sets only', () async {
      final session = await start();
      final exerciseId = session.exercises.single.sessionExerciseId;

      await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: '8a000000-0000-4000-8000-000000000041',
            sessionExerciseId: exerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 10,
            loadKg: 20,
            performedAt: now,
          ),
          SetLogInput(
            clientSetId: '8a000000-0000-4000-8000-000000000042',
            sessionExerciseId: exerciseId,
            setNumber: 2,
            completionState: SetCompletionState.skipped,
            performedAt: now,
          ),
        ],
      );

      now = now.add(const Duration(minutes: 30));
      final result = await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 1710,
      );

      expect(result.status, WorkoutSessionStatus.completed);
      expect(result.alreadyCompleted, isFalse);
      expect(result.totals.completedSets, 1);
      expect(result.totals.skippedSets, 1);
      expect(result.totals.totalReps, 10);
      expect(result.totals.totalVolumeKg, 200);
      // Asia/Riyadh is UTC+3, so 19:10Z is still the same local date.
      expect(result.finishedLocalDate, '2026-09-02');
    });

    test('a completion replay converges without a second write', () async {
      await start();
      now = now.add(const Duration(minutes: 30));

      final first = await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 600,
      );
      final replay = await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 600,
      );

      expect(first.alreadyCompleted, isFalse);
      expect(replay.alreadyCompleted, isTrue);
      expect(replay.finishedAt, first.finishedAt);
      expect(replay.activeDurationSeconds, first.activeDurationSeconds);
    });

    test('completing an abandoned session is a conflict', () async {
      await start();
      await backend.abandonWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
      );

      await expectLater(
        backend.completeWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now,
          activeDurationSeconds: 60,
        ),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.code, 'code', AzmErrorCode.sessionNotActive)
              .having((f) => f.details['status'], 'status', 'abandoned'),
        ),
      );
    });

    test('a finished_at before started_at is out of range', () async {
      await start();
      await expectLater(
        backend.completeWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now.subtract(const Duration(hours: 1)),
          activeDurationSeconds: 60,
        ),
        throwsA(
          predicate<Object>(
            (e) => codeOf(e) == AzmErrorCode.timestampOutOfRange,
          ),
        ),
      );
    });

    test('an active duration above elapsed plus 60s is invalid', () async {
      await start();
      now = now.add(const Duration(minutes: 10));

      await expectLater(
        backend.completeWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now,
          activeDurationSeconds: 700,
        ),
        throwsA(
          isA<AzmFailure>()
              .having(
                (f) => f.code,
                'code',
                AzmErrorCode.sessionDurationInvalid,
              )
              .having(
                (f) => f.details['field'],
                'field',
                'p_active_duration_seconds',
              ),
        ),
      );
    });

    test('a session longer than 24 hours is invalid', () async {
      await start();
      now = now.add(const Duration(hours: 25));

      await expectLater(
        backend.completeWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now,
          activeDurationSeconds: 3600,
        ),
        throwsA(
          isA<AzmFailure>()
              .having(
                (f) => f.code,
                'code',
                AzmErrorCode.sessionDurationInvalid,
              )
              // `field: finished_at`, as the server names it for the
              // 24-hour cap (rpc-workout-runtime 1.0.2, error-codes 1.1.1).
              .having((f) => f.details['field'], 'field', 'finished_at'),
        ),
      );
    });

    test('completing every program day completes the enrollment', () async {
      final session = await start();
      now = now.add(const Duration(minutes: 30));
      var result = await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 600,
      );
      expect(
        result.enrollment!.status,
        EnrollmentStatus.active,
        reason: 'one of two days is done',
      );

      await backend.startWorkout(
        clientSessionId: otherClientId,
        enrollmentId: session.enrollmentId!,
        programDayId: dayTwo,
        startedAt: now,
      );
      now = now.add(const Duration(minutes: 30));
      result = await backend.completeWorkout(
        clientSessionId: otherClientId,
        finishedAt: now,
        activeDurationSeconds: 600,
      );

      expect(result.enrollment!.status, EnrollmentStatus.completed);
      expect(result.enrollment!.completedAt, isNotNull);
    });
  });

  group('abandon_workout', () {
    test('abandoning twice is idempotent and keeps the set logs', () async {
      final session = await start();
      final exerciseId = session.exercises.single.sessionExerciseId;
      await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: '8a000000-0000-4000-8000-000000000041',
            sessionExerciseId: exerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 8,
            performedAt: now,
          ),
        ],
      );

      final first = await backend.abandonWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
      );
      final second = await backend.abandonWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
      );

      expect(first.alreadyAbandoned, isFalse);
      expect(second.alreadyAbandoned, isTrue);
      expect(second.finishedAt, first.finishedAt);

      // A replay of the same set after abandonment is `unchanged`, not an
      // error, so a queued batch converges.
      final replay = await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: '8a000000-0000-4000-8000-000000000041',
            sessionExerciseId: exerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 8,
            performedAt: now,
          ),
        ],
      );
      expect(replay.results.single.outcome, SetLogOutcome.unchanged);
    });

    test('abandoning a completed session is a conflict', () async {
      await start();
      now = now.add(const Duration(minutes: 30));
      await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 600,
      );

      await expectLater(
        backend.abandonWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now,
        ),
        throwsA(
          predicate<Object>((e) => codeOf(e) == AzmErrorCode.sessionNotActive),
        ),
      );
    });

    test('a new set after abandonment is rejected', () async {
      final session = await start();
      await backend.abandonWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
      );

      await expectLater(
        backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            SetLogInput(
              clientSetId: '8a000000-0000-4000-8000-000000000043',
              sessionExerciseId: session.exercises.single.sessionExerciseId,
              setNumber: 3,
              completionState: SetCompletionState.completed,
              reps: 8,
              performedAt: now,
            ),
          ],
        ),
        throwsA(
          predicate<Object>((e) => codeOf(e) == AzmErrorCode.sessionNotActive),
        ),
      );
    });
  });

  group('progress metrics (contracts/backend/metrics.v1.md)', () {
    // `metrics_current_streak()`'s own two correction notes (S17-D06,
    // S17-D09) exist because a first draft counted every *unscheduled*
    // calendar day toward the streak, so it grew by one per idle day
    // forever. That exact bug was reintroduced in this session's first
    // draft of the mock port — invisible against these tests' fixed clock
    // (the widget tests never advance `now` past the fixture's own
    // `started_on`), but caught on the device pass, where the real wall
    // clock ran days ahead of the hard-coded enrollment date. These two
    // tests pin the corrected behaviour directly against the mock.

    test('an idle caller with every scheduled day done: no growth, then M2 '
        'ends the run after three idle days', () async {
      final enrollment = await enroll();
      final dayOneStart = await backend.startWorkout(
        clientSessionId: clientSessionId,
        enrollmentId: enrollment.enrollmentId,
        programDayId: dayOne,
        startedAt: now,
      );
      await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: 'streak-set-1',
            sessionExerciseId: dayOneStart.exercises.first.sessionExerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 10,
            performedAt: now,
          ),
        ],
      );
      await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 0,
      );

      // Day 4 (offset 3 from `started_on`), the fixture's second and
      // last scheduled day.
      now = now.add(const Duration(days: 3));
      const secondClientSessionId = '7d6c5b4a-0000-4000-8000-000000000099';
      final dayTwoStart = await backend.startWorkout(
        clientSessionId: secondClientSessionId,
        enrollmentId: enrollment.enrollmentId,
        programDayId: dayTwo,
        startedAt: now,
      );
      await backend.recordSetLogs(
        clientSessionId: secondClientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: 'streak-set-2',
            sessionExerciseId: dayTwoStart.exercises.first.sessionExerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 10,
            performedAt: now,
          ),
        ],
      );
      await backend.completeWorkout(
        clientSessionId: secondClientSessionId,
        finishedAt: now,
        activeDurationSeconds: 0,
      );

      final fresh = await backend.fetchCurrentStreak();
      expect(fresh.streakDays, 2);
      expect(fresh.completedToday, isTrue);

      // Nothing left scheduled; idling must not add a streak day per idle
      // day (the regression). Two idle days are the M2 rest allowance
      // (metrics 1.1.0): the run holds.
      now = now.add(const Duration(days: 3));
      final rested = await backend.fetchCurrentStreak();
      expect(rested.streakDays, 2);
      expect(rested.completedToday, isFalse);

      // FW2b, metrics 1.1.0 (M2, FW1-D06): outside the programme's span
      // three idle days in a row break the run, so a long idle reads 0. It
      // read 2 under 1.0.0; the server's own T-128/T-133 moved the same
      // way in FW1. FW3 measured this history on development: 2 three days
      // after day 4, 0 ninety days after it (evidence/fw3, S3).
      now = now.add(const Duration(days: 87));
      final idle = await backend.fetchCurrentStreak();
      expect(idle.streakDays, 0);
      expect(idle.completedToday, isFalse);
    });

    test('a missed scheduled day breaks the run', () async {
      final enrollment = await enroll();
      final dayOneStart = await backend.startWorkout(
        clientSessionId: clientSessionId,
        enrollmentId: enrollment.enrollmentId,
        programDayId: dayOne,
        startedAt: now,
      );
      await backend.recordSetLogs(
        clientSessionId: clientSessionId,
        sets: <SetLogInput>[
          SetLogInput(
            clientSetId: 'streak-set-3',
            sessionExerciseId: dayOneStart.exercises.first.sessionExerciseId,
            setNumber: 1,
            completionState: SetCompletionState.completed,
            reps: 10,
            performedAt: now,
          ),
        ],
      );
      await backend.completeWorkout(
        clientSessionId: clientSessionId,
        finishedAt: now,
        activeDurationSeconds: 0,
      );

      // Day 4 (offset 3) came and went with no completed session.
      now = now.add(const Duration(days: 10));
      final streak = await backend.fetchCurrentStreak();
      expect(streak.streakDays, 0);
      expect(streak.completedToday, isFalse);
    });

    test('a caller with no enrollment and no completed session reads zero, not null', () async {
      final streak = await backend.fetchCurrentStreak();
      expect(streak.streakDays, 0);
      expect(streak.asOfDate, isNotEmpty);
      expect(streak.completedToday, isFalse);
    });

    // S18: the mock and the real server must answer the same numbers for the
    // same history, or every test that runs on mocks is measuring something
    // the product does not do. S16's streak bug was exactly this class of
    // divergence, and only a device run caught it.
    //
    // The expectations below are not derived from the mock. They are the
    // numbers `metrics_totals`, `metrics_weekly_goal`,
    // `metrics_program_progress` and `metrics_current_streak()` actually
    // returned for this history on the development project
    // (`<dev-project-ref>`, migrations 19/19) on 2026-09-09, read under
    // the synthetic user's own JWT and reconciled in the same run against
    // raw `workout_sessions`/`set_logs` aggregates. The history is rebuilt
    // here through the same RPC sequence, on the same two-day program
    // (`home-start`, offsets 0 and 3), with the clock moved to the same
    // local dates. The run's own table is in the S18 handoff.
    test(
      'the mock answers the same numbers the server did for one history',
      () async {
        Future<String> activeEnrollmentId() async =>
            (await backend.fetchActiveEnrollment(locale: 'en'))!.id;

        Future<void> session(
          String client,
          String day,
          String setId, {
          required int reps,
          double? loadKg,
          required int activeSeconds,
          bool abandon = false,
        }) async {
          // `now` is the moment the session ends: the mock refuses a
          // `finished_at` more than five minutes ahead of its own clock, and
          // `active_duration_seconds` may not exceed the wall time between
          // start and finish. Both mirror the real RPC's checks.
          final startedAt = now.subtract(
            Duration(seconds: activeSeconds + 600),
          );
          final started = await backend.startWorkout(
            clientSessionId: client,
            enrollmentId: await activeEnrollmentId(),
            programDayId: day,
            startedAt: startedAt,
          );
          await backend.recordSetLogs(
            clientSessionId: client,
            sets: <SetLogInput>[
              SetLogInput(
                clientSetId: setId,
                sessionExerciseId: started.exercises.first.sessionExerciseId,
                setNumber: 1,
                completionState: SetCompletionState.completed,
                reps: reps,
                loadKg: loadKg,
                performedAt: now,
              ),
            ],
          );
          if (abandon) {
            await backend.abandonWorkout(
              clientSessionId: client,
              finishedAt: now,
            );
          } else {
            await backend.completeWorkout(
              clientSessionId: client,
              finishedAt: now,
              activeDurationSeconds: activeSeconds,
            );
          }
        }

        // Enrollment 1, started 2026-08-28: both scheduled days trained on
        // time, which auto-completes it.
        now = DateTime.utc(2026, 8, 28, 6, 40);
        await enroll();
        final firstStart = await backend.startWorkout(
          clientSessionId: 's18-a',
          enrollmentId: await activeEnrollmentId(),
          programDayId: dayOne,
          startedAt: now.subtract(const Duration(seconds: 2100)),
        );
        await backend.recordSetLogs(
          clientSessionId: 's18-a',
          sets: <SetLogInput>[
            SetLogInput(
              clientSetId: 's18-a-1',
              sessionExerciseId: firstStart.exercises.first.sessionExerciseId,
              setNumber: 1,
              completionState: SetCompletionState.completed,
              reps: 10,
              loadKg: 20,
              performedAt: now,
            ),
            SetLogInput(
              clientSetId: 's18-a-2',
              sessionExerciseId: firstStart.exercises.first.sessionExerciseId,
              setNumber: 2,
              completionState: SetCompletionState.completed,
              reps: 8,
              loadKg: 20,
              performedAt: now,
            ),
            SetLogInput(
              clientSetId: 's18-a-3',
              sessionExerciseId: firstStart.exercises.first.sessionExerciseId,
              setNumber: 3,
              completionState: SetCompletionState.skipped,
              performedAt: now,
            ),
          ],
        );
        await backend.completeWorkout(
          clientSessionId: 's18-a',
          finishedAt: now,
          activeDurationSeconds: 1500,
        );

        now = DateTime.utc(2026, 8, 31, 6, 30);
        await session(
          's18-b',
          dayTwo,
          's18-b-1',
          reps: 12,
          activeSeconds: 1200,
        );

        // Enrollment 2 on the same program, started 2026-09-07.
        now = DateTime.utc(2026, 9, 7, 6, 20);
        await backend.enrollInProgram(
          clientEnrollmentId: otherClientId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        await session(
          's18-c',
          dayOne,
          's18-c-1',
          reps: 5,
          loadKg: 10,
          activeSeconds: 900,
        );

        // One session quit the next day with a set already logged: partial
        // since 1.6.0; it counts toward the set-level totals and active time
        // but not the completed or abandoned counters.
        now = DateTime.utc(2026, 9, 8, 6, 10);
        await session(
          's18-d',
          dayTwo,
          's18-d-1',
          reps: 3,
          loadKg: 5,
          activeSeconds: 0,
          abandon: true,
        );

        now = DateTime.utc(2026, 9, 9, 6);

        // rpc-workout-runtime 1.6.0 / metrics 1.3.0 (RFC-0010 §C.6, PRG1):
        // the quit with a completed set now ends `partial`, not abandoned
        // (S18 measured 1 abandoned under 1.0.0), and its active time counts:
        // the deprecated two-argument call stores the elapsed 600 s.
        final totals = await backend.fetchMetricsTotals();
        expect(totals.sessionsCompleted, 3);
        expect(totals.sessionsAbandoned, 0);
        expect(totals.activeDurationSeconds, 3600 + 600);
        expect(totals.totalReps, 38);
        expect(totals.totalVolumeKg, 425);
        expect(totals.setsCompleted, 5);
        expect(totals.setsSkipped, 1);

        final weekly = await backend.fetchMetricsWeeklyGoal();
        expect(weekly!.weeklyGoalTarget, 3);
        expect(weekly.weekStart, '2026-09-07');
        expect(weekly.weekEnd, '2026-09-13');
        expect(weekly.completedDaysThisWeek, 1);

        final progress = await backend.fetchMetricsProgramProgress();
        expect(progress.length, 2);
        expect(progress.first.startedOn, '2026-09-07');
        expect(progress.first.enrollmentStatus, EnrollmentStatus.active);
        expect(progress.first.programTotalDays, 2);
        expect(progress.first.completedDays, 1);
        expect(progress.last.startedOn, '2026-08-28');
        expect(progress.last.enrollmentStatus, EnrollmentStatus.completed);
        expect(progress.last.programTotalDays, 2);
        expect(progress.last.completedDays, 2);

        // The server answered 3 here under metrics 1.0.0 (S18). Metrics 1.1.0
        // (M2, FW1-D06) breaks the run on 2026-09-06: 09-01..09-06 lie
        // outside both enrolments' spans (08-28..08-31, 09-07..09-10) with no
        // completed session, so only 09-07 counts. Re-derived from the
        // `20261021180001` SQL by FW2b, then re-measured on development by
        // FW3 (2026-10-22, S18 rule): the same history, every instant moved
        // 43 days so 2026-09-09 is the server's today, answered 1 and the
        // same totals, weekly goal and progress
        // (docs/handoffs/evidence/fw3/rolled-back-result.json, S4).
        final streak = await backend.fetchCurrentStreak();
        expect(streak.streakDays, 1);
        expect(streak.asOfDate, '2026-09-09');
        expect(streak.completedToday, isFalse);
      },
    );

    test(
      'the history read carries every enrollment, not just the active one',
      () async {
        now = DateTime.utc(2026, 8, 28, 6, 40);
        final first = await enroll();
        final started = await backend.startWorkout(
          clientSessionId: clientSessionId,
          enrollmentId: first.enrollmentId,
          programDayId: dayOne,
          startedAt: now.subtract(const Duration(seconds: 900)),
        );
        await backend.recordSetLogs(
          clientSessionId: clientSessionId,
          sets: <SetLogInput>[
            SetLogInput(
              clientSetId: 'history-1',
              sessionExerciseId: started.exercises.first.sessionExerciseId,
              setNumber: 1,
              completionState: SetCompletionState.completed,
              reps: 10,
              performedAt: now,
            ),
          ],
        );
        await backend.completeWorkout(
          clientSessionId: clientSessionId,
          finishedAt: now,
          activeDurationSeconds: 600,
        );
        await backend.leaveProgram(enrollmentId: first.enrollmentId);

        now = DateTime.utc(2026, 9, 7, 6, 20);
        final second = await backend.enrollInProgram(
          clientEnrollmentId: otherClientId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        await backend.startWorkout(
          clientSessionId: 's18-history-2',
          enrollmentId: second.enrollmentId,
          programDayId: dayOne,
          startedAt: now,
        );

        // The enrollment-scoped read still answers for one enrollment only.
        final scoped = await backend.fetchEnrollmentSessions(
          enrollmentId: second.enrollmentId,
        );
        expect(scoped.length, 1);

        final history = await backend.fetchSessionHistory();
        expect(history.length, 2);
        expect(history.first.startedAt.isAfter(history.last.startedAt), isTrue);

        final left = history.last;
        expect(left.enrollmentId, first.enrollmentId);
        expect(left.status, WorkoutSessionStatus.completed);
        // The server's own stamp, in the profile timezone, not a device
        // conversion: 2026-08-28 06:40Z is 09:40 in Asia/Riyadh.
        expect(left.finishedLocalDate, '2026-08-28');
        expect(left.day?.weekNumber, 1);
        expect(left.day?.dayNumber, 1);

        // An active session carries no `finished_local_date`, exactly as the
        // schema's own status check requires.
        expect(history.first.finishedLocalDate, isNull);
        expect(history.first.enrollmentId, second.enrollmentId);
      },
    );
  });

  group('forced failures', () {
    test('every AZM code can be produced on every operation', () async {
      Future<void> call(MockOperation operation) {
        switch (operation) {
          case MockOperation.fetchProfile:
            return backend.fetchProfile();
          case MockOperation.fetchExerciseReleases:
            return backend.fetchExerciseReleases(
              const CatalogQuery(locale: 'ar'),
            );
          case MockOperation.fetchMuscleGroups:
            return backend.fetchMuscleGroups(locale: 'ar');
          case MockOperation.fetchActiveEnrollment:
            return backend.fetchActiveEnrollment(locale: 'ar');
          case MockOperation.fetchPublishedProgramReleases:
            return backend.fetchPublishedProgramReleases(locale: 'ar');
          case MockOperation.fetchPersonalPlanListing:
            return backend.fetchPersonalPlanListing(
              locale: 'ar',
              level: 'beginner',
              focus: 'full_body',
            );
          case MockOperation.fetchContentSections:
            return backend.fetchContentSections(
              surface: SectionSurface.home,
              locale: 'ar',
            );
          case MockOperation.fetchWorkoutRelease:
            return backend.fetchWorkoutRelease(
              locale: 'ar',
              workoutReleaseId: MockBackend.workoutReleaseOneId,
            );
          case MockOperation.fetchEnrollmentSessions:
            return backend.fetchEnrollmentSessions(enrollmentId: 'x');
          case MockOperation.fetchSessionHistory:
            return backend.fetchSessionHistory();
          case MockOperation.fetchFreeWorkoutListings:
            return backend.fetchFreeWorkoutListings(locale: 'ar');
          case MockOperation.fetchWorkoutsWithExercise:
            return backend.fetchWorkoutsWithExercise(
              locale: 'ar',
              exerciseReleaseId: 'x',
            );
          case MockOperation.fetchMetricsTotals:
            return backend.fetchMetricsTotals();
          case MockOperation.fetchMetricsWeeklyGoal:
            return backend.fetchMetricsWeeklyGoal();
          case MockOperation.fetchMetricsProgramProgress:
            return backend.fetchMetricsProgramProgress();
          case MockOperation.fetchCurrentStreak:
            return backend.fetchCurrentStreak();
          case MockOperation.fetchOwnPremiumGrants:
            return backend.fetchOwnPremiumGrants();
          case MockOperation.fetchGatedProgramReleaseIds:
            return backend.fetchGatedProgramReleaseIds();
          case MockOperation.fetchFreeAccessUntil:
            return backend.fetchFreeAccessUntil();
          case MockOperation.enrollInProgram:
            return enroll();
          case MockOperation.leaveProgram:
            return backend.leaveProgram(enrollmentId: 'x');
          case MockOperation.startWorkout:
            return backend.startWorkout(
              clientSessionId: clientSessionId,
              enrollmentId: 'x',
              programDayId: dayOne,
              startedAt: now,
            );
          case MockOperation.startFreeWorkout:
            return backend.startFreeWorkout(
              clientSessionId: clientSessionId,
              workoutReleaseId: 'x',
              startedAt: now,
            );
          case MockOperation.fetchSessionByClientId:
            return backend.fetchSessionByClientId(clientSessionId);
          case MockOperation.upsertSessionFeedback:
            return backend.upsertSessionFeedback(
              sessionId: 'x',
              feel: 'too_easy',
            );
          case MockOperation.fetchSessionFeedback:
            return backend.fetchSessionFeedback();
          case MockOperation.fetchCurrentAdjustment:
            return backend.fetchCurrentAdjustment(enrollmentId: 'x');
          case MockOperation.adjustProgramDifficulty:
            return backend.adjustProgramDifficulty(
              clientAdjustmentId: 'x',
              enrollmentId: 'x',
              level: 1,
              source: AdjustmentSource.userChoice,
            );
          case MockOperation.fetchSessionAdjustmentLevels:
            return backend.fetchSessionAdjustmentLevels();
          case MockOperation.deleteMyAccount:
            return backend.deleteMyAccount();
          case MockOperation.fetchConsentStatus:
            return backend.fetchConsentStatus();
          case MockOperation.changeConsent:
            return backend.changeHealthNoticeConsent(
              clientChangeId: 'c-forced',
              change: ConsentChangeKind.withdrawn,
            );
          case MockOperation.deleteTrainingHistory:
            return backend.deleteTrainingHistory();
          case MockOperation.resetProgress:
            return backend.resetProgress(clientRequestId: 'r');
          case MockOperation.fetchBestStreak:
            return backend.fetchBestStreak();
          case MockOperation.fetchWeightMeasurements:
            return backend.fetchWeightMeasurements();
          case MockOperation.fetchLatestHeightMeasurement:
            return backend.fetchLatestHeightMeasurement();
          case MockOperation.upsertBodyMeasurement:
            return backend.upsertBodyMeasurement(
              clientMeasurementId: 'x',
              measuredAt: now,
              weightKg: 70,
            );
          case MockOperation.updateWeekStartsOn:
            return backend.updateWeekStartsOn(6);
          case MockOperation.fetchCustomLibrary:
            return backend.fetchCustomLibrary(locale: 'ar');
          case MockOperation.fetchExerciseMediaSlots:
            return backend.fetchExerciseMediaSlots(exerciseId: 'any');
          case MockOperation.fetchCustomWorkouts:
            return backend.fetchCustomWorkouts();
          case MockOperation.saveCustomWorkout:
            return backend.saveCustomWorkout(
              customWorkoutId: 'x',
              baseRevision: null,
              name: 'x',
              restSeconds: 20,
              items: const <CustomWorkoutItem>[],
            );
          case MockOperation.deleteCustomWorkout:
            return backend.deleteCustomWorkout('x');
          case MockOperation.startCustomWorkout:
            return backend.startCustomWorkout(
              clientSessionId: 'x',
              customWorkoutId: 'x',
              title: 'x',
              restSeconds: 20,
              items: const <CustomWorkoutStartItem>[],
              startedAt: now,
            );
          case MockOperation.resumeWorkout:
            return backend.resumeWorkout(
              clientSessionId: 'x',
              sourceClientSessionId: 'y',
              startedAt: now,
            );
          case MockOperation.fetchProgramListingRows:
            return backend.fetchProgramListingRows();
          case MockOperation.restartProgram:
            return backend.restartProgram(
              enrollmentId: 'e-forced',
              clientEnrollmentId: 'c-forced',
            );
          case MockOperation.exportMyData:
            return backend.exportMyDataPage(
              clientRequestId: 'e-forced',
              sections: dataExportSections,
            );
          case MockOperation.recordSetLogs:
            return backend.recordSetLogs(
              clientSessionId: clientSessionId,
              sets: const <SetLogInput>[],
            );
          case MockOperation.completeWorkout:
            return backend.completeWorkout(
              clientSessionId: clientSessionId,
              finishedAt: now,
              activeDurationSeconds: 1,
            );
          case MockOperation.abandonWorkout:
            return backend.abandonWorkout(
              clientSessionId: clientSessionId,
              finishedAt: now,
            );
          case MockOperation.fetchGoals:
            return backend.fetchGoals(locale: 'ar');
          case MockOperation.fetchEquipment:
            return backend.fetchEquipment(locale: 'ar');
          case MockOperation.fetchCurrentLegalDocuments:
            return backend.fetchCurrentLegalDocuments(locale: 'ar');
          case MockOperation.upsertProfilePreferences:
            return backend.upsertProfilePreferences(
              locale: 'ar',
              timezone: 'Asia/Riyadh',
              unitSystem: UnitSystem.metric,
              fitnessLevel: FitnessLevel.beginner,
              trainingDaysPerWeek: 3,
              preferredSessionDurationSeconds: 1800,
            );
          case MockOperation.replaceUserGoals:
            return backend.replaceUserGoals(const <String>['g1']);
          case MockOperation.replaceUserEquipment:
            return backend.replaceUserEquipment(const <String>['e1']);
          case MockOperation.insertConsents:
            return backend.insertConsents(const <String>[]);
          case MockOperation.completeOnboarding:
            return backend.completeOnboarding();
        }
      }

      for (final operation in MockOperation.values) {
        for (final code in AzmErrorCode.values) {
          backend.failNext(operation, code);
          await expectLater(
            call(operation),
            throwsA(isA<AzmFailure>().having((f) => f.code, 'code', code)),
            reason: 'failed to produce ${code.wireName} on ${operation.name}',
          );
        }
      }
    });

    test('a forced failure applies once', () async {
      backend.failNext(MockOperation.fetchProfile, AzmErrorCode.authRequired);
      await expectLater(backend.fetchProfile(), throwsA(isA<AzmFailure>()));
      expect(await backend.fetchProfile(), isNotNull);
    });

    test('transport kinds can be produced without an AZM code', () async {
      backend.failNextWithKind(
        MockOperation.fetchExerciseReleases,
        AzmErrorKind.network,
      );
      await expectLater(
        backend.fetchExerciseReleases(const CatalogQuery(locale: 'ar')),
        throwsA(
          isA<AzmFailure>()
              .having((f) => f.kind, 'kind', AzmErrorKind.network)
              .having((f) => f.code, 'code', isNull),
        ),
      );
    });
  });
}
