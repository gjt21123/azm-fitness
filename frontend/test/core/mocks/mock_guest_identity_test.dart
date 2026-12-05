import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The S18 rule for SA1f: `MockBackend`'s guest behaviour is the server's,
/// record for record, as SA1b measured it on the development project
/// (`contracts/backend/auth-guest.v1.md`, "Fixtures for the client mock";
/// `docs/handoffs/evidence/sa1b/guest-live.txt`).
void main() {
  Matcher failsWith(AuthFailureReason reason) => throwsA(
    isA<AuthFailure>().having((failure) => failure.reason, 'reason', reason),
  );

  test('a guest is a new user with a session and no rows', () async {
    final backend = MockBackend();
    expect(await backend.fetchProfile(), isNotNull, reason: 'fixture user');

    await backend.signInAsGuest();
    // Server: `user.is_anonymous = true`, JWT `is_anonymous = true`.
    expect(backend.hasCurrentSession, isTrue);
    expect(backend.currentSessionIsGuest, isTrue);
    // Server: a new anonymous user has no `profiles` row.
    expect(await backend.fetchProfile(), isNull);
    expect(await backend.fetchActiveEnrollment(locale: 'en'), isNull);
  });

  test('an email of another account answers 422 email_exists', () async {
    final backend = MockBackend()..addConfirmedAccount('taken@example.test');
    await backend.signInAsGuest();
    // Measured case-insensitively.
    await expectLater(
      backend.linkEmail(email: 'TAKEN@example.test'),
      failsWith(AuthFailureReason.emailAlreadyRegistered),
    );
    expect(backend.currentSessionIsGuest, isTrue);
  });

  test('Google switched off answers 400 provider_disabled', () async {
    final backend = MockBackend();
    await backend.signInAsGuest();
    await expectLater(
      backend.linkGoogle(
        idToken: MockBackend.googleIdTokenFor('g@example.test'),
      ),
      failsWith(AuthFailureReason.providerDisabled),
    );
    await expectLater(
      backend.signInWithGoogle(
        idToken: MockBackend.googleIdTokenFor('g@example.test'),
      ),
      failsWith(AuthFailureReason.providerDisabled),
    );
  });

  test('linking keeps the data: same profile and enrolment after it', () async {
    final backend = MockBackend(googleEnabled: true);
    await backend.signInAsGuest();
    await backend.upsertProfilePreferences(
      locale: 'en',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1200,
    );
    final goals = await backend.fetchGoals(locale: 'en');
    await backend.replaceUserGoals(<String>[goals.first.id]);
    final documents = await backend.fetchCurrentLegalDocuments(locale: 'en');
    await backend.insertConsents(
      documents.map((document) => document.id).toList(),
    );
    final profile = await backend.completeOnboarding();
    await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await backend.linkGoogle(
      idToken: MockBackend.googleIdTokenFor('g@example.test'),
    );
    expect(backend.currentSessionIsGuest, isFalse);
    expect((await backend.fetchProfile())?.userId, profile.userId);
    expect(await backend.fetchActiveEnrollment(locale: 'en'), isNotNull);
  });

  test('restore reports a guest session as a guest', () async {
    final backend = MockBackend();
    await backend.signInAsGuest();
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).restore();
    final session = container.read(sessionControllerProvider);
    expect(session.isSignedIn, isTrue);
    expect(session.isGuest, isTrue);
    expect(session.isOnboarded, isFalse);

    await container.read(sessionControllerProvider.notifier).signOut();
    expect(container.read(sessionControllerProvider).isGuest, isFalse);
    expect(backend.hasCurrentSession, isFalse);
  });
}
