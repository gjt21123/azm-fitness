import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/error_mapper.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// SB3b: error-codes 1.5.0 on the client: the two new codes, `57014`, and
/// the "renew the health notice" message for a start refused by the consent
/// gate.
void main() {
  late AppL10n arabic;
  late AppL10n english;
  const mapper = AzmErrorMapper();

  setUpAll(() async {
    arabic = await AppL10n.delegate.load(const Locale('ar'));
    english = await AppL10n.delegate.load(const Locale('en'));
  });

  test('CONSENT_STATE_INVALID and RATE_LIMITED map with their details', () {
    final invalid = mapper.mapPostgrest(
      code: 'PT422',
      message: 'CONSENT_STATE_INVALID',
      details: '{"reason": "not_in_force", "document_kind": "health_notice"}',
    );
    expect(invalid.code, AzmErrorCode.consentStateInvalid);
    expect(invalid.details['reason'], 'not_in_force');
    expect(invalid.isRetryable, isFalse);

    final limited = mapper.mapPostgrest(
      code: 'PT429',
      message: 'RATE_LIMITED',
      details: '{"retry_after_seconds": 3600}',
    );
    expect(limited.code, AzmErrorCode.rateLimited);
    expect(limited.httpStatus, 429);
    expect(limited.kind, AzmErrorKind.validation);
    expect(limited.retryAfter, const Duration(hours: 1));
    expect(limited.isRetryable, isFalse);
  });

  test('an unknown PT429 is a validation failure, not unknown', () {
    final failure = mapper.mapPostgrest(code: 'PT429', message: 'NEW_CODE');
    expect(failure.kind, AzmErrorKind.validation);
  });

  test('57014 is a retryable server failure', () {
    final failure = mapper.mapPostgrest(
      code: '57014',
      message: 'canceling statement due to statement timeout',
    );
    expect(failure.kind, AzmErrorKind.server);
    expect(failure.httpStatus, 500);
    expect(failure.isRetryable, isTrue);
  });

  test('a start refused for consents points to Privacy & your data', () {
    final refused = AzmFailure.code(
      AzmErrorCode.onboardingIncomplete,
      details: const <String, Object?>{
        'missing': <String>['consents'],
      },
    );
    expect(refused.isConsentNotInForce, isTrue);
    expect(refused.localizedMessage(english), contains('Privacy & your data'));
    expect(refused.localizedMessage(arabic), contains('الخصوصية وبياناتك'));

    // Any other missing prerequisite keeps the generic onboarding message.
    final incomplete = AzmFailure.code(
      AzmErrorCode.onboardingIncomplete,
      details: const <String, Object?>{
        'missing': <String>['consents', 'goal'],
      },
    );
    expect(incomplete.isConsentNotInForce, isFalse);
    expect(
      incomplete.localizedMessage(english),
      english.error_onboarding_incomplete,
    );
  });
}
