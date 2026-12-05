import '../../app/l10n/app_localizations.dart';
import 'azm_error.dart';

/// Resolves an [AzmFailure] to a user-facing string.
///
/// The client owns the strings (`contracts/backend/error-codes.v1.md`,
/// "Localization"): each AZM code has one ARB key `error_<code>` in both `ar`
/// and `en`, and each client kind has a generic fallback. The switches below
/// are exhaustive on purpose — adding a code to [AzmErrorCode] without adding
/// its string is a compile error, not a silent English leak.
///
/// Messages never echo `details` values; those are for retry actions only.
extension AzmFailureMessages on AzmFailure {
  String localizedMessage(AppL10n l10n) {
    final code = this.code;
    if (code == null) return _kindMessage(l10n, kind);
    if (isConsentNotInForce) return l10n.privacyRecordingPausedError;
    return _codeMessage(l10n, code);
  }
}

String _kindMessage(AppL10n l10n, AzmErrorKind kind) {
  switch (kind) {
    case AzmErrorKind.network:
      return l10n.error_kind_network;
    case AzmErrorKind.authExpired:
      return l10n.error_kind_auth_expired;
    case AzmErrorKind.forbidden:
      return l10n.error_kind_forbidden;
    case AzmErrorKind.notFound:
      return l10n.error_kind_not_found;
    case AzmErrorKind.conflict:
      return l10n.error_kind_conflict;
    case AzmErrorKind.validation:
      return l10n.error_kind_validation;
    case AzmErrorKind.precondition:
      return l10n.error_kind_precondition;
    case AzmErrorKind.server:
      return l10n.error_kind_server;
    case AzmErrorKind.unknown:
      return l10n.error_kind_unknown;
  }
}

String _codeMessage(AppL10n l10n, AzmErrorCode code) {
  switch (code) {
    case AzmErrorCode.authRequired:
      return l10n.error_auth_required;
    case AzmErrorCode.entitlementRequired:
      return l10n.error_entitlement_required;
    case AzmErrorCode.releaseNotAvailable:
      return l10n.error_release_not_available;
    case AzmErrorCode.enrollmentNotFound:
      return l10n.error_enrollment_not_found;
    case AzmErrorCode.programDayNotFound:
      return l10n.error_program_day_not_found;
    case AzmErrorCode.sessionNotFound:
      return l10n.error_session_not_found;
    case AzmErrorCode.enrollmentActiveExists:
      return l10n.error_enrollment_active_exists;
    case AzmErrorCode.enrollmentNotActive:
      return l10n.error_enrollment_not_active;
    case AzmErrorCode.sessionActiveExists:
      return l10n.error_session_active_exists;
    case AzmErrorCode.sessionNotActive:
      return l10n.error_session_not_active;
    case AzmErrorCode.programDayLocked:
      return l10n.error_program_day_locked;
    case AzmErrorCode.setSlotConflict:
      return l10n.error_set_slot_conflict;
    case AzmErrorCode.idempotencyPayloadMismatch:
      return l10n.error_idempotency_payload_mismatch;
    case AzmErrorCode.onboardingIncomplete:
      return l10n.error_onboarding_incomplete;
    case AzmErrorCode.consentsMissing:
      return l10n.error_consents_missing;
    case AzmErrorCode.payloadTooLarge:
      return l10n.error_payload_too_large;
    case AzmErrorCode.invalidArgument:
      return l10n.error_invalid_argument;
    case AzmErrorCode.timestampOutOfRange:
      return l10n.error_timestamp_out_of_range;
    case AzmErrorCode.sessionDurationInvalid:
      return l10n.error_session_duration_invalid;
    case AzmErrorCode.substitutionInvalid:
      return l10n.error_substitution_invalid;
    case AzmErrorCode.setLogInvalid:
      return l10n.error_set_log_invalid;
    case AzmErrorCode.consentVersionNotCurrent:
      return l10n.error_consent_version_not_current;
    case AzmErrorCode.profileTimezoneInvalid:
      return l10n.error_profile_timezone_invalid;
    case AzmErrorCode.profileInvalid:
      return l10n.error_profile_invalid;
    case AzmErrorCode.feedbackInvalid:
      return l10n.error_feedback_invalid;
    case AzmErrorCode.adjustmentInvalid:
      return l10n.error_adjustment_invalid;
    case AzmErrorCode.adjustmentUnavailable:
      return l10n.error_adjustment_unavailable;
    case AzmErrorCode.consentStateInvalid:
      return l10n.error_consent_state_invalid;
    case AzmErrorCode.rateLimited:
      return l10n.error_rate_limited;
    case AzmErrorCode.customWorkoutNotFound:
      return l10n.error_custom_workout_not_found;
    case AzmErrorCode.customWorkoutConflict:
      return l10n.error_custom_workout_conflict;
    case AzmErrorCode.customWorkoutLimitReached:
      return l10n.error_custom_workout_limit_reached;
    case AzmErrorCode.customExerciseUnavailable:
      return l10n.error_custom_exercise_unavailable;
    case AzmErrorCode.sessionNotResumable:
      return l10n.prg1ErrorSessionNotResumable;
    case AzmErrorCode.sessionEmpty:
      return l10n.prg1ErrorSessionEmpty;
  }
}
