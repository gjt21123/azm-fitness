import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/error_mapper.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Asserts the mapper against `contracts/backend/error-codes.v1.md` v1.3.0:
/// the transport-mapping table row by row, then every AZM code.
void main() {
  const mapper = AzmErrorMapper();

  group('transport mapping table', () {
    test('no connectivity or timeout is a network failure', () {
      expect(
        mapper.map(const SocketException('offline')).kind,
        AzmErrorKind.network,
      );
      expect(mapper.map(TimeoutException('slow')).kind, AzmErrorKind.network);

      final network = mapper.map(const SocketException('offline'));
      expect(
        network.isRetryable,
        isTrue,
        reason: 'the contract retries network failures with the same keys',
      );
    });

    test('PGRST301 and HTTP 401 are auth_expired', () {
      expect(
        mapper.mapPostgrest(code: 'PGRST301', message: 'JWT expired').kind,
        AzmErrorKind.authExpired,
      );
      expect(
        mapper.mapPostgrest(code: '401', message: 'Unauthorized').kind,
        AzmErrorKind.authExpired,
      );
      expect(
        mapper.map(const AuthException('expired', statusCode: '401')).kind,
        AzmErrorKind.authExpired,
      );
    });

    test('42501 and HTTP 403 without an AZM code are forbidden', () {
      final failure = mapper.mapPostgrest(
        code: '42501',
        message: 'permission denied for table profiles',
      );
      expect(failure.kind, AzmErrorKind.forbidden);
      expect(failure.code, isNull);
      expect(failure.isRetryable, isFalse);
    });

    test('PGRST116 is not_found', () {
      expect(
        mapper.mapPostgrest(code: 'PGRST116', message: 'no rows').kind,
        AzmErrorKind.notFound,
      );
    });

    test('23505 and 23503 without an AZM code are conflicts', () {
      expect(
        mapper.mapPostgrest(code: '23505', message: 'duplicate key').kind,
        AzmErrorKind.conflict,
      );
      expect(
        mapper.mapPostgrest(code: '23503', message: 'fk violation').kind,
        AzmErrorKind.conflict,
      );
    });

    test('22xxx and 23514 without an AZM code are validation failures', () {
      expect(
        mapper.mapPostgrest(code: '22007', message: 'invalid date').kind,
        AzmErrorKind.validation,
      );
      expect(
        mapper
            .mapPostgrest(code: '22P02', message: 'invalid input syntax')
            .kind,
        AzmErrorKind.validation,
      );
      expect(
        mapper.mapPostgrest(code: '23514', message: 'check violation').kind,
        AzmErrorKind.validation,
      );
    });

    test('HTTP 5xx is a retryable server failure', () {
      final failure = mapper.mapPostgrest(code: '503', message: 'unavailable');
      expect(failure.kind, AzmErrorKind.server);
      expect(failure.isRetryable, isTrue);
    });

    test('an unknown AZM code keeps the PTnnn status semantics', () {
      // "Unknown AZM codes map to the generic localized string for their
      // client kind."
      final failure = mapper.mapPostgrest(
        code: 'PT409',
        message: 'SOMETHING_NEW',
      );
      expect(failure.code, isNull);
      expect(failure.kind, AzmErrorKind.conflict);
      expect(failure.httpStatus, 409);
      expect(failure.l10nKey, 'error_kind_conflict');
    });

    test('nothing recognisable stays unknown rather than being guessed', () {
      final failure = mapper.map(StateError('boom'));
      expect(failure.kind, AzmErrorKind.unknown);
      expect(failure.code, isNull);
    });
  });

  group('AZM code table', () {
    test('every documented code round-trips from the wire', () {
      for (final code in AzmErrorCode.values) {
        final failure = mapper.mapPostgrest(
          code: code.sqlState,
          message: code.wireName,
        );
        expect(failure.code, code, reason: 'failed for ${code.wireName}');
        expect(
          failure.kind,
          code.kind,
          reason: 'wrong kind for ${code.wireName}',
        );
        expect(
          failure.httpStatus,
          code.httpStatus,
          reason: 'wrong status for ${code.wireName}',
        );
        expect(failure.l10nKey, 'error_${code.wireName.toLowerCase()}');
      }
    });

    test('the code table matches the contract exactly', () {
      // Guards against a silent edit: the wire name, SQLSTATE and HTTP status
      // of every row of `error-codes.v1.md`.
      const expected = <String, List<Object>>{
        'AUTH_REQUIRED': <Object>['PT401', 401],
        'ENTITLEMENT_REQUIRED': <Object>['PT403', 403],
        'RELEASE_NOT_AVAILABLE': <Object>['PT404', 404],
        'ENROLLMENT_NOT_FOUND': <Object>['PT404', 404],
        'PROGRAM_DAY_NOT_FOUND': <Object>['PT404', 404],
        'SESSION_NOT_FOUND': <Object>['PT404', 404],
        'ENROLLMENT_ACTIVE_EXISTS': <Object>['PT409', 409],
        'ENROLLMENT_NOT_ACTIVE': <Object>['PT409', 409],
        'SESSION_ACTIVE_EXISTS': <Object>['PT409', 409],
        'SESSION_NOT_ACTIVE': <Object>['PT409', 409],
        // 1.8.0 (PRG2); PRG1 adds SESSION_NOT_RESUMABLE and SESSION_EMPTY.
        'PROGRAM_DAY_LOCKED': <Object>['PT409', 409],
        'SET_SLOT_CONFLICT': <Object>['PT409', 409],
        'IDEMPOTENCY_PAYLOAD_MISMATCH': <Object>['PT409', 409],
        'ONBOARDING_INCOMPLETE': <Object>['PT412', 412],
        'CONSENTS_MISSING': <Object>['PT412', 412],
        'PAYLOAD_TOO_LARGE': <Object>['PT413', 413],
        'INVALID_ARGUMENT': <Object>['PT422', 422],
        'TIMESTAMP_OUT_OF_RANGE': <Object>['PT422', 422],
        'SESSION_DURATION_INVALID': <Object>['PT422', 422],
        'SUBSTITUTION_INVALID': <Object>['PT422', 422],
        'SET_LOG_INVALID': <Object>['PT422', 422],
        'CONSENT_VERSION_NOT_CURRENT': <Object>['PT422', 422],
        'PROFILE_TIMEZONE_INVALID': <Object>['PT422', 422],
        'PROFILE_INVALID': <Object>['PT422', 422],
        'FEEDBACK_INVALID': <Object>['PT422', 422],
        'ADJUSTMENT_INVALID': <Object>['PT422', 422],
        'ADJUSTMENT_UNAVAILABLE': <Object>['PT412', 412],
        'CONSENT_STATE_INVALID': <Object>['PT422', 422],
        'RATE_LIMITED': <Object>['PT429', 429],
        'CUSTOM_WORKOUT_NOT_FOUND': <Object>['PT404', 404],
        'CUSTOM_WORKOUT_CONFLICT': <Object>['PT409', 409],
        'CUSTOM_WORKOUT_LIMIT_REACHED': <Object>['PT409', 409],
        'CUSTOM_EXERCISE_UNAVAILABLE': <Object>['PT422', 422],
        // error-codes 1.8.0 (PRG1; PRG2 adds PROGRAM_DAY_LOCKED).
        'SESSION_NOT_RESUMABLE': <Object>['PT409', 409],
        'SESSION_EMPTY': <Object>['PT409', 409],
      };

      expect(AzmErrorCode.values.length, expected.length);
      for (final code in AzmErrorCode.values) {
        final row = expected[code.wireName];
        expect(
          row,
          isNotNull,
          reason: '${code.wireName} is not in the contract table',
        );
        expect(code.sqlState, row![0]);
        expect(code.httpStatus, row[1]);
      }
    });

    test('retry advice follows the contract', () {
      // Only AUTH_REQUIRED is retried, and only after a refresh.
      for (final code in AzmErrorCode.values) {
        final failure = AzmFailure.code(code);
        expect(
          failure.isRetryable,
          code == AzmErrorCode.authRequired,
          reason: 'wrong retry advice for ${code.wireName}',
        );
      }
    });
  });

  group('details payload', () {
    test('the contract failure example decodes to ids only', () {
      final body = jsonDecode(
        ContractFixtures.enrollmentActiveExistsErrorJson,
      ) as Map<String, dynamic>;

      final failure = mapper.mapPostgrest(
        code: body['code'] as String?,
        message: body['message'] as String?,
        details: body['details'],
        hint: body['hint'] as String?,
      );

      expect(failure.code, AzmErrorCode.enrollmentActiveExists);
      expect(failure.httpStatus, 409);
      expect(failure.details, <String, Object?>{
        'active_enrollment_id': 'b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d',
        'active_client_enrollment_id': '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      });
    });

    test('a PostgrestException is unwrapped like the raw envelope', () {
      final failure = mapper.map(
        const PostgrestException(
          message: 'SET_SLOT_CONFLICT',
          code: 'PT409',
          details: '{"index":2,"existing_client_set_id":"8a000000-0000-4000-8000-000000000041"}',
        ),
      );

      expect(failure.code, AzmErrorCode.setSlotConflict);
      expect(failure.details['index'], 2);
    });

    test('a prose details string does not become a payload', () {
      final failure = mapper.mapPostgrest(
        code: '42501',
        message: 'permission denied',
        details: 'permission denied for table workout_sessions',
      );
      expect(failure.details, isEmpty);
    });
  });
}
