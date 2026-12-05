import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:flutter_test/flutter_test.dart';

/// SB3b: the mock implements the three RFC-0005 RPCs and the consent gate
/// from `rpc-account.v1.md` 1.1.0, `rpc-workout-runtime.v1.md` 1.3.0 and
/// `rpc-program-enrollment.v1.md` 1.1.0, so the UI is built against the
/// documented behaviour (the same cases SB3a proved over PostgREST).
void main() {
  const email = 'sb3b@example.test';
  const dayOne = 'd1000000-0000-4000-8000-000000000001';
  var now = DateTime.utc(2026, 10, 22, 18);
  late MockBackend backend;

  setUp(() async {
    now = DateTime.utc(2026, 10, 22, 18);
    backend = MockBackend(clock: () => now)..addConfirmedAccount(email);
    await backend.signInWithPassword(email: email, password: 'password-123');
  });

  Future<String> enrolAndStart(String clientSessionId) async {
    final enrolment = await backend.enrollInProgram(
      clientEnrollmentId: 'enrol-$clientSessionId',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await backend.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrolment.enrollmentId,
      programDayId: dayOne,
      startedAt: now,
    );
    return enrolment.enrollmentId;
  }

  Matcher consentGate() => isA<AzmFailure>()
      .having((f) => f.code, 'code', AzmErrorCode.onboardingIncomplete)
      .having((f) => f.isConsentNotInForce, 'consents only', isTrue);

  test('the onboarded caller holds four grants in force', () async {
    final overview = ConsentOverview(await backend.fetchConsentStatus());
    for (final kind in LegalDocumentKind.values) {
      expect(overview.of(kind).state, ConsentState.accepted, reason: '$kind');
    }
    expect(overview.recordingTraining, isTrue);
  });

  test(
    'a withdrawal destroys training records and gates every start',
    () async {
      final enrolmentId = await enrolAndStart('s-1');

      final result = await backend.changeHealthNoticeConsent(
        clientChangeId: 'w-1',
        change: ConsentChangeKind.withdrawn,
      );
      expect(result.created, isTrue);
      expect(result.deleted?.sessions, 1);
      expect(result.deleted?.enrollments, 1);
      expect(await backend.fetchSessionHistory(), isEmpty);
      expect(await backend.fetchActiveEnrollment(locale: 'en'), isNull);

      final overview = ConsentOverview(await backend.fetchConsentStatus());
      expect(
        overview.of(LegalDocumentKind.healthNotice).state,
        ConsentState.withdrawn,
      );
      expect(overview.of(LegalDocumentKind.terms).state, ConsentState.accepted);

      await expectLater(
        backend.enrollInProgram(
          clientEnrollmentId: 'enrol-2',
          programReleaseId: MockBackend.knownProgramReleaseId,
        ),
        throwsA(consentGate()),
      );
      await expectLater(
        backend.startWorkout(
          clientSessionId: 's-2',
          enrollmentId: enrolmentId,
          programDayId: dayOne,
          startedAt: now,
        ),
        throwsA(consentGate()),
      );
      await expectLater(
        backend.startFreeWorkout(
          clientSessionId: 's-3',
          workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
          startedAt: now,
        ),
        throwsA(consentGate()),
      );
    },
  );

  test('replays, mismatches and state errors follow the contract', () async {
    await backend.changeHealthNoticeConsent(
      clientChangeId: 'w-1',
      change: ConsentChangeKind.withdrawn,
    );
    final replay = await backend.changeHealthNoticeConsent(
      clientChangeId: 'w-1',
      change: ConsentChangeKind.withdrawn,
    );
    expect(replay.created, isFalse);
    expect(replay.deleted, isNull);

    await expectLater(
      backend.changeHealthNoticeConsent(
        clientChangeId: 'w-1',
        change: ConsentChangeKind.renewed,
      ),
      throwsA(
        isA<AzmFailure>().having(
          (f) => f.code,
          'code',
          AzmErrorCode.idempotencyPayloadMismatch,
        ),
      ),
    );
    await expectLater(
      backend.changeHealthNoticeConsent(
        clientChangeId: 'w-2',
        change: ConsentChangeKind.withdrawn,
      ),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.code, 'code', AzmErrorCode.consentStateInvalid)
            .having((f) => f.details['reason'], 'reason', 'not_in_force'),
      ),
    );

    final renewed = await backend.changeHealthNoticeConsent(
      clientChangeId: 'r-1',
      change: ConsentChangeKind.renewed,
    );
    expect(renewed.created, isTrue);
    final again = await backend.changeHealthNoticeConsent(
      clientChangeId: 'r-2',
      change: ConsentChangeKind.renewed,
    );
    expect(again.created, isFalse);
    expect(again.changeId, isNull);

    // Recording resumed: a start works again.
    await enrolAndStart('s-after');
  });

  test('the twenty-first consent change in 24 hours is rate limited', () async {
    for (var i = 0; i < 20; i++) {
      await backend.changeHealthNoticeConsent(
        clientChangeId: 'c-$i',
        change: i.isEven
            ? ConsentChangeKind.withdrawn
            : ConsentChangeKind.renewed,
      );
    }
    await expectLater(
      backend.changeHealthNoticeConsent(
        clientChangeId: 'c-20',
        change: ConsentChangeKind.withdrawn,
      ),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.code, 'code', AzmErrorCode.rateLimited)
            .having((f) => f.retryAfter, 'retry after', isNotNull),
      ),
    );
  });

  test(
    'delete_training_history keeps consents and answers zeros on retry',
    () async {
      await enrolAndStart('s-1');
      final first = await backend.deleteTrainingHistory();
      expect(first.sessions, 1);
      expect(first.enrollments, 1);
      final retry = await backend.deleteTrainingHistory();
      expect(retry.sessions, 0);
      expect(retry.enrollments, 0);
      expect(backend.healthNoticeWithdrawn, isFalse);
      await enrolAndStart('s-2');
    },
  );

  Future<Map<String, Object?>> exportAll(String id) async {
    final page = await backend.exportMyDataPage(
      clientRequestId: id,
      sections: dataExportSections,
    );
    expect(page.nextAfterSessionId, isNull);
    return page.body;
  }

  test('three exports per 24 hours; a replay is free', () async {
    for (final id in <String>['e-1', 'e-2', 'e-3']) {
      final export = await exportAll(id);
      expect(export['format'], 'azm-data-export');
      expect(export['format_version'], 1);
    }
    // A replay of a request in the window uses no slot.
    await exportAll('e-2');
    await expectLater(
      exportAll('e-4'),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.code, 'code', AzmErrorCode.rateLimited)
            .having(
              (f) => f.retryAfter,
              'retry after',
              const Duration(hours: 24),
            ),
      ),
    );
    now = now.add(const Duration(hours: 24));
    await exportAll('e-4');
  });

  test(
    'the first page carries every data-export 1.0.0 top-level key',
    () async {
      await enrolAndStart('s-1');
      final export = await exportAll('e-1');
      for (final key in <String>[
        'format',
        'format_version',
        'generated_at',
        'user_id',
        'locale',
        'account',
        'profile',
        'goals',
        'equipment',
        'consents',
        'body_measurements',
        'entitlements',
        'enrollments',
        'workout_sessions',
        'export_requests',
      ]) {
        expect(export.containsKey(key), isTrue, reason: key);
      }
      expect((export['workout_sessions']! as List<Object?>).length, 1);
      expect((export['consents']! as List<Object?>).length, 4);
    },
  );
}
