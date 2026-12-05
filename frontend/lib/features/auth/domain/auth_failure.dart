/// Failures from Supabase Auth (GoTrue) operations.
///
/// Email/password auth (D-001) has no accepted contract file the way the Data
/// API and RPCs do (`contracts/backend/error-codes.v1.md` is scoped to those),
/// so this classification is owned entirely by the frontend, mirrors the
/// `AzmFailure`/`AzmErrorMapper` shape for consistency, and never touches that
/// contract. [MockBackend] and [SupabaseBackend] both throw this from the six
/// auth methods on [AzmBackend]; every other method keeps throwing
/// [AzmFailure] as before.
library;

import '../../../core/deeplinks/azm_deep_links.dart';

enum AuthFailureReason {
  /// Sign-in with an email/password pair that does not match.
  invalidCredentials,

  /// Sign-up with an email that already has a confirmed account.
  emailAlreadyRegistered,

  /// Sign-in before the account's confirmation link was used.
  emailNotConfirmed,

  /// Sign-up with a password the server rejects as too weak.
  weakPassword,

  /// Sign-up or reset request with a malformed email address.
  invalidEmail,

  /// A confirmation or reset link's token is valid but past its window.
  linkExpired,

  /// A confirmation or reset link's token is missing, malformed or already
  /// used.
  linkInvalid,

  /// The server throttled repeated attempts.
  tooManyRequests,

  /// Linking a Google identity that already belongs to another account
  /// (`identity_already_exists`, `contracts/backend/auth-guest.v1.md`). The
  /// email counterpart is [emailAlreadyRegistered] (`422 email_exists`).
  identityAlreadyExists,

  /// Google sign-in is not available in this build or on the server
  /// (`400 provider_disabled`, or no client ID configured).
  providerDisabled,

  /// The user closed the Google account picker. Not an error to show.
  cancelled,

  /// No connectivity or a timeout.
  network,

  /// The server failed unexpectedly (5xx).
  server,

  /// Nothing above matched. Reported, never guessed at.
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.reason, {this.cause});

  final AuthFailureReason reason;
  final Object? cause;

  @override
  String toString() => 'AuthFailure(reason: $reason)';
}

/// Maps a deep link's `error_code` to the reason the deep-link screens render.
///
/// `otp_expired` is GoTrue's code for a used, expired or unknown link and
/// `access_denied` is the coarse `error` beside it; [AzmDeepLinks.parse] adds
/// [AzmDeepLinks.linkInvalidCode] for a link that carries nothing at all.
AuthFailure authFailureForLinkErrorCode(String errorCode) {
  return switch (errorCode) {
    AzmDeepLinks.otpExpiredCode ||
    'access_denied' => const AuthFailure(AuthFailureReason.linkExpired),
    _ => const AuthFailure(AuthFailureReason.linkInvalid),
  };
}
