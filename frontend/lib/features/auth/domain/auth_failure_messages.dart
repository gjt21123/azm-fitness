import '../../../app/l10n/app_localizations.dart';
import 'auth_failure.dart';

/// Resolves an [AuthFailure] to a user-facing string.
///
/// Mirrors `core/errors/failure_messages.dart`: one ARB key per reason in both
/// `ar` and `en`, and the switch is exhaustive on purpose so a new
/// [AuthFailureReason] without a string is a compile error, not a silent
/// English leak.
extension AuthFailureMessages on AuthFailure {
  String localizedMessage(AppL10n l10n) {
    switch (reason) {
      case AuthFailureReason.invalidCredentials:
        return l10n.authErrorInvalidCredentials;
      case AuthFailureReason.emailAlreadyRegistered:
        return l10n.authErrorEmailAlreadyRegistered;
      case AuthFailureReason.emailNotConfirmed:
        return l10n.authErrorEmailNotConfirmed;
      case AuthFailureReason.weakPassword:
        return l10n.authErrorWeakPassword;
      case AuthFailureReason.invalidEmail:
        return l10n.authErrorInvalidEmail;
      case AuthFailureReason.linkExpired:
        return l10n.authErrorLinkExpired;
      case AuthFailureReason.linkInvalid:
        return l10n.authErrorLinkInvalid;
      case AuthFailureReason.tooManyRequests:
        return l10n.authErrorTooManyRequests;
      case AuthFailureReason.identityAlreadyExists:
        return l10n.authErrorIdentityAlreadyExists;
      case AuthFailureReason.providerDisabled:
        return l10n.authErrorGoogleUnavailable;
      case AuthFailureReason.cancelled:
        return l10n.authErrorGoogleCancelled;
      case AuthFailureReason.network:
        return l10n.error_kind_network;
      case AuthFailureReason.server:
        return l10n.error_kind_server;
      case AuthFailureReason.unknown:
        return l10n.error_kind_unknown;
    }
  }
}
