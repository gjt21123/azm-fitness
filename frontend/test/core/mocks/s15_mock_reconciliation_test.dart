import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/ids/client_ids.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// The S14 reconciliation rules the mock must reproduce so the player is
/// tested against the real ones (`contracts/README.md`, "Frontend impact of
/// the S14 1.0.1/1.0.2/1.1.1 changes"): the `ONBOARDING_INCOMPLETE.missing`
/// vocabulary and the 24-hour cap on `abandon_workout`.
void main() {
  test('ONBOARDING_INCOMPLETE names what is missing, in the contract '
      'vocabulary and order (T-108)', () async {
    final backend = MockBackend(onboarded: false);

    Future<List<Object?>> missing() async {
      try {
        await backend.enrollInProgram(
          clientEnrollmentId: ClientIds.newId(),
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
      } on AzmFailure catch (failure) {
        expect(failure.code, AzmErrorCode.onboardingIncomplete);
        return failure.details['missing'] as List<Object?>;
      }
      fail('expected ONBOARDING_INCOMPLETE');
    }

    expect(await missing(), <String>[
      'consents',
      'goal',
      'fitness_level',
      'training_days_per_week',
    ]);

    await backend.upsertProfilePreferences(
      locale: 'en',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1800,
    );
    expect(await missing(), <String>['consents', 'goal']);

    final goals = await backend.fetchGoals(locale: 'en');
    await backend.replaceUserGoals(<String>[goals.first.id]);
    final documents = await backend.fetchCurrentLegalDocuments(locale: 'en');
    await backend.insertConsents(
      documents.map((document) => document.id).toList(),
    );
    expect(await missing(), <String>[
      'onboarding_completed_at',
    ], reason: 'every prerequisite exists, only the completion was never sent');

    await backend.completeOnboarding();
    final result = await backend.enrollInProgram(
      clientEnrollmentId: ClientIds.newId(),
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    expect(result.created, isTrue);
  });

  test('abandon_workout refuses a finished_at past the 24-hour cap and '
      'accepts the boundary (T-109)', () async {
    var now = DateTime.utc(2026, 9, 2, 18, 40);
    final backend = MockBackend(clock: () => now);
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: ClientIds.newId(),
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final clientSessionId = ClientIds.newId();
    final startedAt = now.subtract(const Duration(hours: 30));
    await backend.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrollment.enrollmentId,
      programDayId: 'd1000000-0000-4000-8000-000000000001',
      startedAt: startedAt,
    );

    await expectLater(
      backend.abandonWorkout(clientSessionId: clientSessionId, finishedAt: now),
      throwsA(
        isA<AzmFailure>()
            .having((f) => f.code, 'code', AzmErrorCode.sessionDurationInvalid)
            .having((f) => f.details['field'], 'field', 'finished_at'),
      ),
    );

    final closed = await backend.abandonWorkout(
      clientSessionId: clientSessionId,
      finishedAt: startedAt.add(const Duration(hours: 24)),
    );
    expect(closed.alreadyAbandoned, isFalse);

    now = now.add(const Duration(minutes: 1));
    final replay = await backend.abandonWorkout(
      clientSessionId: clientSessionId,
      finishedAt: startedAt.add(const Duration(hours: 24)),
    );
    expect(replay.alreadyAbandoned, isTrue);
  });
}
