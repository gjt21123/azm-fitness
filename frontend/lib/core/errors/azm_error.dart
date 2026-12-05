/// Client-side model of `contracts/backend/error-codes.v1.md` (version 1.7.0,
/// plus 1.8.0's `PROGRAM_DAY_LOCKED` from PRG2; PRG1 adds 1.8.0's
/// `SESSION_NOT_RESUMABLE` and `SESSION_EMPTY`).
///
/// Every code and every client kind in that contract is represented here, so a
/// compile error appears the day the contract adds one.
library;

/// The client classification a failure ends up in.
///
/// `contracts/backend/error-codes.v1.md`, "Transport mapping" and the
/// `Client kind` column of the AZM code table.
enum AzmErrorKind {
  network,
  authExpired,
  forbidden,
  notFound,
  conflict,
  validation,
  precondition,
  server,

  /// Nothing in the contract matched. Reported, never retried blindly.
  unknown;

  /// The retry policy the contract attaches to the kind. Codes may narrow it.
  bool get isRetryable =>
      this == AzmErrorKind.network || this == AzmErrorKind.server;
}

/// Every AZM domain code the client can receive.
enum AzmErrorCode {
  authRequired('AUTH_REQUIRED', 'PT401', 401, AzmErrorKind.authExpired),
  entitlementRequired(
    'ENTITLEMENT_REQUIRED',
    'PT403',
    403,
    AzmErrorKind.forbidden,
  ),
  releaseNotAvailable(
    'RELEASE_NOT_AVAILABLE',
    'PT404',
    404,
    AzmErrorKind.notFound,
  ),
  enrollmentNotFound(
    'ENROLLMENT_NOT_FOUND',
    'PT404',
    404,
    AzmErrorKind.notFound,
  ),
  programDayNotFound(
    'PROGRAM_DAY_NOT_FOUND',
    'PT404',
    404,
    AzmErrorKind.notFound,
  ),
  sessionNotFound('SESSION_NOT_FOUND', 'PT404', 404, AzmErrorKind.notFound),
  enrollmentActiveExists(
    'ENROLLMENT_ACTIVE_EXISTS',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),
  enrollmentNotActive(
    'ENROLLMENT_NOT_ACTIVE',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),
  sessionActiveExists(
    'SESSION_ACTIVE_EXISTS',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),
  sessionNotActive('SESSION_NOT_ACTIVE', 'PT409', 409, AzmErrorKind.conflict),

  /// 1.8.0 (RFC-0010 §E): `start_workout` for a day after the enrolment's
  /// frontier (`program_day_id`, `next_program_day_id`). Not retried; the
  /// client refreshes the programme map.
  programDayLocked('PROGRAM_DAY_LOCKED', 'PT409', 409, AzmErrorKind.conflict),
  setSlotConflict('SET_SLOT_CONFLICT', 'PT409', 409, AzmErrorKind.conflict),
  idempotencyPayloadMismatch(
    'IDEMPOTENCY_PAYLOAD_MISMATCH',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),
  onboardingIncomplete(
    'ONBOARDING_INCOMPLETE',
    'PT412',
    412,
    AzmErrorKind.precondition,
  ),
  consentsMissing('CONSENTS_MISSING', 'PT412', 412, AzmErrorKind.precondition),
  payloadTooLarge('PAYLOAD_TOO_LARGE', 'PT413', 413, AzmErrorKind.validation),
  invalidArgument('INVALID_ARGUMENT', 'PT422', 422, AzmErrorKind.validation),
  timestampOutOfRange(
    'TIMESTAMP_OUT_OF_RANGE',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),
  sessionDurationInvalid(
    'SESSION_DURATION_INVALID',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),
  substitutionInvalid(
    'SUBSTITUTION_INVALID',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),
  setLogInvalid('SET_LOG_INVALID', 'PT422', 422, AzmErrorKind.validation),
  consentVersionNotCurrent(
    'CONSENT_VERSION_NOT_CURRENT',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),
  profileTimezoneInvalid(
    'PROFILE_TIMEZONE_INVALID',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),
  profileInvalid('PROFILE_INVALID', 'PT422', 422, AzmErrorKind.validation),

  /// 1.3.0: the `session_feedback` trigger; the answer is dropped, never
  /// shown (RFC-0004 §B.4).
  feedbackInvalid('FEEDBACK_INVALID', 'PT422', 422, AzmErrorKind.validation),

  /// 1.3.0: `adjust_program_difficulty` (`rule`: `out_of_range`,
  /// `no_change`, `rate_limit`).
  adjustmentInvalid(
    'ADJUSTMENT_INVALID',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),

  /// 1.3.0: no approved rule version here; the client hides the entry.
  adjustmentUnavailable(
    'ADJUSTMENT_UNAVAILABLE',
    'PT412',
    412,
    AzmErrorKind.precondition,
  ),

  /// 1.5.0: `change_consent` (`reason`: `not_withdrawable`, `not_in_force`,
  /// `version_not_current`); the client refreshes the consent status.
  consentStateInvalid(
    'CONSENT_STATE_INVALID',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),

  /// 1.5.0: `export_my_data` and `change_consent` over their 24-hour limits
  /// (`retry_after_seconds`). Never retried automatically.
  rateLimited('RATE_LIMITED', 'PT429', 429, AzmErrorKind.validation),

  /// 1.7.0: `save_custom_workout` with a base revision for a definition the
  /// caller no longer has (`custom_workout_id`); offer "Save as new".
  customWorkoutNotFound(
    'CUSTOM_WORKOUT_NOT_FOUND',
    'PT404',
    404,
    AzmErrorKind.notFound,
  ),

  /// 1.7.0: a stale base revision (`current_revision`); offer "Load latest"
  /// or "Keep mine".
  customWorkoutConflict(
    'CUSTOM_WORKOUT_CONFLICT',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),

  /// 1.7.0: a create at 50 definitions (`limit`).
  customWorkoutLimitReached(
    'CUSTOM_WORKOUT_LIMIT_REACHED',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),

  /// 1.7.0: an item's exercise is not in the library, or its release is
  /// unknown or not published (`index`, `exercise_id` or
  /// `exercise_release_id`, `reason`). Final during a replay.
  customExerciseUnavailable(
    'CUSTOM_EXERCISE_UNAVAILABLE',
    'PT422',
    422,
    AzmErrorKind.validation,
  ),

  /// error-codes 1.8.0 (RFC-0010 §C.4): `resume_workout` refused the
  /// source (`session_id`, `reason`: `not_partial`, `already_resumed`,
  /// `enrollment_not_active`, `release_unavailable`). Not retried: Continue
  /// is hidden and History re-read.
  sessionNotResumable(
    'SESSION_NOT_RESUMABLE',
    'PT409',
    409,
    AzmErrorKind.conflict,
  ),

  /// error-codes 1.8.0 (D-057): `complete_workout` on a session with no
  /// completed set (`session_id`); it stays active and is ended with
  /// `abandon_workout`.
  sessionEmpty('SESSION_EMPTY', 'PT409', 409, AzmErrorKind.conflict);

  const AzmErrorCode(this.wireName, this.sqlState, this.httpStatus, this.kind);

  /// The value the server puts in the PostgREST `message` field.
  final String wireName;

  /// The `PTnnn` SQLSTATE that sets the HTTP status.
  final String sqlState;
  final int httpStatus;
  final AzmErrorKind kind;

  /// ARB key for the localized message: `error_<code in lower case>`.
  String get l10nKey => 'error_${wireName.toLowerCase()}';

  static AzmErrorCode? fromWire(String? message) {
    if (message == null) return null;
    for (final code in AzmErrorCode.values) {
      if (code.wireName == message) return code;
    }
    return null;
  }
}

/// A failure the UI can render and a controller can act on.
class AzmFailure implements Exception {
  const AzmFailure({
    required this.kind,
    this.code,
    this.details = const <String, Object?>{},
    this.sqlState,
    this.httpStatus,
    this.rawMessage,
    this.cause,
  });

  /// A failure carrying a known AZM domain code.
  factory AzmFailure.code(
    AzmErrorCode code, {
    Map<String, Object?> details = const <String, Object?>{},
    Object? cause,
  }) {
    return AzmFailure(
      kind: code.kind,
      code: code,
      details: details,
      sqlState: code.sqlState,
      httpStatus: code.httpStatus,
      rawMessage: code.wireName,
      cause: cause,
    );
  }

  final AzmErrorKind kind;

  /// Null when the server did not send a documented AZM code.
  final AzmErrorCode? code;

  /// Ids and indexes only; never rendered to the user except as retry targets.
  final Map<String, Object?> details;

  final String? sqlState;
  final int? httpStatus;
  final String? rawMessage;
  final Object? cause;

  /// Retry advice from the contract. Unknown AZM codes fall back to the kind.
  bool get isRetryable {
    switch (code) {
      case AzmErrorCode.authRequired:
        // "after refresh" — one retry once the session is refreshed.
        return true;
      case null:
        return kind.isRetryable;
      default:
        return false;
    }
  }

  /// RFC-0005 §C.5: a start or an enrolment refused because a consent is no
  /// longer in force (`ONBOARDING_INCOMPLETE` with `missing` exactly
  /// `["consents"]`), for example after the health notice was withdrawn. The
  /// message points to Settings → Privacy & your data, where it is renewed.
  bool get isConsentNotInForce {
    if (code != AzmErrorCode.onboardingIncomplete) return false;
    final missing = details['missing'];
    return missing is List &&
        missing.length == 1 &&
        missing.first == 'consents';
  }

  /// `RATE_LIMITED`'s `retry_after_seconds`, or null.
  Duration? get retryAfter {
    if (code != AzmErrorCode.rateLimited) return null;
    final seconds = details['retry_after_seconds'];
    return seconds is num ? Duration(seconds: seconds.toInt()) : null;
  }

  /// ARB key for the message: the code key when known, the kind key otherwise.
  String get l10nKey => code?.l10nKey ?? 'error_kind_${_kindSnake(kind)}';

  static String _kindSnake(AzmErrorKind kind) {
    switch (kind) {
      case AzmErrorKind.network:
        return 'network';
      case AzmErrorKind.authExpired:
        return 'auth_expired';
      case AzmErrorKind.forbidden:
        return 'forbidden';
      case AzmErrorKind.notFound:
        return 'not_found';
      case AzmErrorKind.conflict:
        return 'conflict';
      case AzmErrorKind.validation:
        return 'validation';
      case AzmErrorKind.precondition:
        return 'precondition';
      case AzmErrorKind.server:
        return 'server';
      case AzmErrorKind.unknown:
        return 'unknown';
    }
  }

  @override
  String toString() =>
      'AzmFailure(kind: $kind, code: ${code?.wireName}, sqlState: $sqlState, '
      'http: $httpStatus, details: $details)';
}
