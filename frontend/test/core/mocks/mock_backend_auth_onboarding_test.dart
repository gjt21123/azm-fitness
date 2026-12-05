import 'package:azm_app/core/deeplinks/azm_deep_links.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/domain/auth_event.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:flutter_test/flutter_test.dart';

/// Proves the mock reproduces email/password auth (D-001, no accepted
/// contract file) and the onboarding write sequence of
/// `contracts/backend/data-access.v1.md` ("Onboarding completion sequence").
void main() {
  const email = 'sara@example.com';
  const password = 'correct-horse-battery';

  late MockBackend backend;

  setUp(() {
    backend = MockBackend(onboarded: false);
  });

  /// Opens the confirmation link the mock "emailed", the way the OS would.
  Future<void> openConfirmationLink(String address) =>
      backend.handleAuthDeepLink(backend.confirmationLinkFor(address));

  group('sign-up', () {
    test(
      'creates a pending, unconfirmed account and a confirmation token',
      () async {
        expect(backend.confirmationTokenFor(email), isNull);
        await backend.signUpWithPassword(email: email, password: password);
        expect(backend.confirmationTokenFor(email), isNotNull);
      },
    );

    test('rejects a malformed email', () async {
      await expectLater(
        backend.signUpWithPassword(email: 'not-an-email', password: password),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.invalidEmail,
          ),
        ),
      );
    });

    test('rejects a password under 8 characters', () async {
      await expectLater(
        backend.signUpWithPassword(email: email, password: 'short'),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.weakPassword,
          ),
        ),
      );
    });

    test(
      'signing up a confirmed email succeeds silently and sends nothing',
      () async {
        // GoTrue's enumeration protection: 200 with an obfuscated user and no
        // email, so the client cannot learn that the address is taken
        // (`contracts/backend/auth-email.v1.md`, client obligation 4).
        await backend.signUpWithPassword(email: email, password: password);
        await openConfirmationLink(email);

        await backend.signUpWithPassword(email: email, password: 'another-one');

        expect(backend.confirmationTokenFor(email), isNull);
        final profile = await backend.signInWithPassword(
          email: email,
          password: password,
        );
        expect(profile, isNotNull, reason: 'the original password still works');
      },
    );

    test('email matching is case-insensitive', () async {
      await backend.signUpWithPassword(email: email, password: password);
      expect(backend.confirmationTokenFor('SARA@EXAMPLE.COM'), isNotNull);
    });
  });

  group('email confirmation', () {
    test('the confirmation link confirms the account and signs in', () async {
      await backend.signUpWithPassword(email: email, password: password);

      final link = backend.confirmationLinkFor(email);
      expect(link.toString(), startsWith(AzmDeepLinks.confirm));
      expect(AzmDeepLinks.parse(link)!.carriesSession, isTrue);

      await backend.handleAuthDeepLink(link);

      expect(backend.confirmationTokenFor(email), isNull);
      expect(backend.lastAuthEvent!.kind, AuthEventKind.signedIn);
      expect(backend.lastAuthEvent!.hasSession, isTrue);
      final profile = await backend.signInWithPassword(
        email: email,
        password: password,
      );
      expect(profile, isNotNull);
    });

    test('replaying the link yields the expired-link redirect', () async {
      await backend.signUpWithPassword(email: email, password: password);
      await openConfirmationLink(email);

      // GoTrue consumed the token, so the same email link now redirects with
      // `error_code=otp_expired`; a stale token never reaches the app.
      final replay = AzmDeepLinks.parse(backend.confirmationLinkFor(email))!;
      expect(replay.errorCode, AzmDeepLinks.otpExpiredCode);
      expect(replay.carriesSession, isFalse);
    });

    test('a link that carries nothing is invalid on sight', () async {
      final link = AzmDeepLinks.parse(Uri.parse(AzmDeepLinks.confirm))!;
      expect(link.errorCode, AzmDeepLinks.linkInvalidCode);
    });

    test('resending issues a fresh token', () async {
      await backend.signUpWithPassword(email: email, password: password);
      final first = backend.confirmationTokenFor(email);

      await backend.resendConfirmationEmail(email: email);
      final second = backend.confirmationTokenFor(email);

      expect(second, isNotNull);
      expect(second, isNot(first));
    });

    test(
      'resending for an unknown or confirmed address is a silent no-op',
      () async {
        await backend.resendConfirmationEmail(email: 'nobody@example.com');
        expect(backend.confirmationTokenFor('nobody@example.com'), isNull);

        await backend.signUpWithPassword(email: email, password: password);
        await openConfirmationLink(email);
        await backend.resendConfirmationEmail(email: email);
        expect(backend.confirmationTokenFor(email), isNull);
      },
    );
  });

  group('sign-in', () {
    Future<void> confirm() async {
      await backend.signUpWithPassword(email: email, password: password);
      await openConfirmationLink(email);
    }

    test('the wrong password is rejected', () async {
      await confirm();
      await expectLater(
        backend.signInWithPassword(email: email, password: 'wrong-password'),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.invalidCredentials,
          ),
        ),
      );
    });

    test('an unregistered email is rejected the same way', () async {
      await expectLater(
        backend.signInWithPassword(
          email: 'nobody@example.com',
          password: password,
        ),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.invalidCredentials,
          ),
        ),
      );
    });

    test('an unconfirmed account cannot sign in', () async {
      await backend.signUpWithPassword(email: email, password: password);
      await expectLater(
        backend.signInWithPassword(email: email, password: password),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.emailNotConfirmed,
          ),
        ),
      );
    });
  });

  group('password reset', () {
    Future<void> confirm() async {
      await backend.signUpWithPassword(email: email, password: password);
      await openConfirmationLink(email);
    }

    test('a requested link never reveals whether the account exists', () async {
      await backend.requestPasswordReset(email: 'nobody@example.com');
      expect(backend.passwordResetTokenFor('nobody@example.com'), isNull);
    });

    test('the recovery link opens a recovery session, then the new '
        'password replaces the old one', () async {
      await confirm();
      await backend.signOut();
      await backend.requestPasswordReset(email: email);

      final link = backend.passwordResetLinkFor(email);
      expect(link.toString(), startsWith(AzmDeepLinks.reset));
      await backend.handleAuthDeepLink(link);
      expect(backend.lastAuthEvent!.kind, AuthEventKind.passwordRecovery);

      await backend.updatePassword(newPassword: 'new-password-1');

      expect(backend.passwordResetTokenFor(email), isNull);
      await expectLater(
        backend.signInWithPassword(email: email, password: password),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.invalidCredentials,
          ),
        ),
        reason: 'the old password stops working immediately',
      );
      final profile = await backend.signInWithPassword(
        email: email,
        password: 'new-password-1',
      );
      expect(profile, isNotNull);
    });

    test(
      'an expired link redirects with otp_expired instead of a token',
      () async {
        await confirm();
        await backend.requestPasswordReset(email: email);
        backend.expirePasswordResetToken(email);

        final link = AzmDeepLinks.parse(backend.passwordResetLinkFor(email))!;
        expect(link.kind, AzmAuthDeepLinkKind.reset);
        expect(link.errorCode, AzmDeepLinks.otpExpiredCode);
        expect(link.carriesSession, isFalse);
      },
    );

    test('updatePassword without a session is refused', () async {
      await expectLater(
        backend.updatePassword(newPassword: 'new-password-1'),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.linkInvalid,
          ),
        ),
      );
    });

    test('a password under 8 characters is refused on the reset', () async {
      await confirm();
      await backend.requestPasswordReset(email: email);
      await backend.handleAuthDeepLink(backend.passwordResetLinkFor(email));

      await expectLater(
        backend.updatePassword(newPassword: 'short'),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.weakPassword,
          ),
        ),
      );
    });
  });

  test(
    'failNextAuth forces a reason on the next call to that operation',
    () async {
      backend.failNextAuth(
        MockAuthOperation.signIn,
        AuthFailureReason.tooManyRequests,
      );
      await expectLater(
        backend.signInWithPassword(email: email, password: password),
        throwsA(
          isA<AuthFailure>().having(
            (f) => f.reason,
            'reason',
            AuthFailureReason.tooManyRequests,
          ),
        ),
      );
    },
  );

  group('reference data', () {
    test('fetchGoals returns the four initial codes, translated', () async {
      final arabic = await backend.fetchGoals(locale: 'ar');
      final english = await backend.fetchGoals(locale: 'en');

      expect(arabic.map((g) => g.code), <String>[
        'fat_loss',
        'muscle_gain',
        'general_fitness',
        'endurance',
      ]);
      expect(english.map((g) => g.id), arabic.map((g) => g.id));
      expect(arabic.first.name, isNot(english.first.name));
    });

    test(
      'fetchEquipment returns the eight initial codes, translated',
      () async {
        final equipment = await backend.fetchEquipment(locale: 'en');
        expect(equipment, hasLength(8));
        expect(equipment.map((e) => e.code), contains('dumbbells'));
      },
    );

    test(
      'fetchCurrentLegalDocuments returns all four kinds, all current',
      () async {
        final documents = await backend.fetchCurrentLegalDocuments(
          locale: 'ar',
        );
        expect(documents, hasLength(4));
        expect(documents.every((d) => d.isCurrent), isTrue);
        expect(
          documents.map((d) => d.documentKind),
          containsAll(<LegalDocumentKind>[
            LegalDocumentKind.terms,
            LegalDocumentKind.privacy,
            LegalDocumentKind.healthNotice,
            LegalDocumentKind.ageEligibility,
          ]),
        );
      },
    );
  });

  group('onboarding write sequence', () {
    Future<List<LegalDocumentVersion>> currentDocuments() =>
        backend.fetchCurrentLegalDocuments(locale: 'ar');

    test('completeOnboarding fails with ONBOARDING_INCOMPLETE first', () async {
      await expectLater(
        backend.completeOnboarding(),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.onboardingIncomplete,
          ),
        ),
      );
    });

    test(
      'ONBOARDING_INCOMPLETE lists exactly the missing prerequisites',
      () async {
        try {
          await backend.completeOnboarding();
          fail('expected ONBOARDING_INCOMPLETE');
        } on AzmFailure catch (failure) {
          expect(
            failure.details['missing'],
            containsAll(<String>[
              'fitness_level',
              'training_days_per_week',
              'goal',
            ]),
          );
        }
      },
    );

    test('CONSENTS_MISSING follows once profile and goals are set', () async {
      await backend.upsertProfilePreferences(
        locale: 'ar',
        timezone: 'Asia/Riyadh',
        unitSystem: UnitSystem.metric,
        fitnessLevel: FitnessLevel.beginner,
        trainingDaysPerWeek: 3,
        preferredSessionDurationSeconds: 1800,
      );
      await backend.replaceUserGoals(<String>['g1']);

      await expectLater(
        backend.completeOnboarding(),
        throwsA(
          isA<AzmFailure>().having(
            (f) => f.code,
            'code',
            AzmErrorCode.consentsMissing,
          ),
        ),
      );
    });

    test(
      'insertConsents rejects an id that is not a current version',
      () async {
        await expectLater(
          backend.insertConsents(const <String>['not-a-real-version-id']),
          throwsA(
            isA<AzmFailure>().having(
              (f) => f.code,
              'code',
              AzmErrorCode.consentVersionNotCurrent,
            ),
          ),
        );
      },
    );

    test('the full sequence completes onboarding', () async {
      await backend.upsertProfilePreferences(
        locale: 'en',
        timezone: 'Asia/Riyadh',
        unitSystem: UnitSystem.imperial,
        fitnessLevel: FitnessLevel.intermediate,
        trainingDaysPerWeek: 4,
        preferredSessionDurationSeconds: 2700,
      );
      await backend.replaceUserGoals(<String>['g1']);
      await backend.replaceUserEquipment(<String>['e1', 'e2']);

      final documents = await currentDocuments();
      await backend.insertConsents(documents.map((d) => d.id).toList());

      final profile = await backend.completeOnboarding();

      expect(profile.isOnboarded, isTrue);
      expect(profile.locale, 'en');
      expect(profile.unitSystem, UnitSystem.imperial);
      expect(profile.fitnessLevel, FitnessLevel.intermediate);
      expect(profile.trainingDaysPerWeek, 4);

      final reloaded = await backend.fetchProfile();
      expect(reloaded!.onboardingCompletedAt, isNotNull);
    });

    test(
      'replaceUserEquipment accepts an empty list ("no equipment")',
      () async {
        await backend.replaceUserEquipment(const <String>[]);
        // No throw is the assertion; equipment is optional per the contract.
      },
    );
  });
}
