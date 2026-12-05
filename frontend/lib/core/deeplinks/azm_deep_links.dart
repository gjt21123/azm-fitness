/// The `com.azm.fit://auth/*` deep links the emailed confirmation and
/// password-reset messages open.
///
/// The shapes here are the client half of
/// `contracts/backend/auth-email.v1.md`: GoTrue verifies the emailed token on
/// its own `/auth/v1/verify` endpoint and then redirects the browser to one of
/// the allow-listed links below. The app therefore never receives a raw token
/// or token hash and never calls `verifyOTP`; it receives either
///
/// - `?code=<pkce code>` (the PKCE flow `bootstrap.dart` sets), or
/// - `#error=access_denied&error_code=otp_expired&error_description=…` when the
///   link was already used, expired or malformed.
///
/// An implicit-flow link (`#access_token=…&refresh_token=…`) is **refused**
/// (S19-F12). The app never asks for one, and gotrue 2.27.2's
/// `getSessionFromUrl` still accepts it under PKCE: another app or a web page
/// opening `com.azm.fit://auth#access_token=<attacker's token>` would sign the
/// user into the attacker's account. Only a `code` in the query carries a
/// session, because PKCE binds it to the verifier stored on this device.
///
/// A `redirect_to` outside the allow-list is silently replaced by `site_url`
/// (`com.azm.fit://auth`), so [AzmDeepLinks.parse] also accepts the bare host
/// and decides the target from the `type` parameter.
library;

import '../../app/router/routes.dart';

/// Which screen an incoming auth deep link belongs to.
enum AzmAuthDeepLinkKind {
  /// The sign-up confirmation link (`type=signup`).
  confirm,

  /// The password-recovery link (`type=recovery`).
  reset,
}

/// A parsed `com.azm.fit://auth/*` link.
class AzmAuthDeepLink {
  const AzmAuthDeepLink({
    required this.uri,
    required this.kind,
    required this.parameters,
    required this.carriesSession,
    this.errorCode,
  });

  /// The link exactly as the OS delivered it.
  final Uri uri;

  final AzmAuthDeepLinkKind kind;

  /// Query and fragment parameters merged into one map, the way GoTrue puts
  /// the PKCE code in the query and the implicit-flow tokens in the fragment.
  final Map<String, String> parameters;

  /// Whether the link carries a PKCE `code` in its query that
  /// `supabase_flutter` can exchange. False for an error link and for an
  /// implicit-flow fragment (S19-F12).
  final bool carriesSession;

  /// GoTrue's `error_code` (`otp_expired`), or [AzmDeepLinks.linkInvalidCode]
  /// when the link carries neither session material nor an error — nothing
  /// would ever arrive for that link, so the screen must not wait for it.
  final String? errorCode;

  bool get isError => errorCode != null;

  /// Where the router should go for this link. The error code travels as a
  /// query parameter so the screen can render its state without waiting for an
  /// auth event that will never come.
  String get routerLocation {
    final path = switch (kind) {
      AzmAuthDeepLinkKind.confirm => AzmRoutes.authConfirmPath,
      AzmAuthDeepLinkKind.reset => AzmRoutes.authResetPath,
    };
    if (errorCode == null) return path;
    return Uri(
      path: path,
      queryParameters: <String, String>{
        AzmDeepLinks.errorCodeParameter: errorCode!,
      },
    ).toString();
  }
}

/// The canonical deep links, mirrored by `backend/supabase/config.toml`
/// (`auth.site_url` and `auth.additional_redirect_urls`) and registered
/// natively in `android/app/src/main/AndroidManifest.xml` and
/// `ios/Runner/Info.plist`.
class AzmDeepLinks {
  const AzmDeepLinks._();

  /// The provisional D-008 bundle id, used as the custom URL scheme.
  static const String scheme = 'com.azm.fit';
  static const String host = 'auth';

  /// `auth.site_url`.
  static const String base = '$scheme://$host';

  /// Link paths. The host is already `auth`, so these are one segment; the
  /// router paths they map to ([AzmRoutes.authConfirmPath],
  /// [AzmRoutes.authResetPath]) repeat it.
  static const String confirmPath = '/confirm';
  static const String resetPath = '/reset';

  /// `emailRedirectTo` for sign-up and confirmation resend.
  static const String confirm = '$base$confirmPath';

  /// `redirectTo` for `resetPasswordForEmail`.
  static const String reset = '$base$resetPath';

  /// Query parameter carrying GoTrue's `error_code` into the app route.
  static const String errorCodeParameter = 'error_code';

  /// Synthetic error code for a link that carries nothing to act on.
  static const String linkInvalidCode = 'link_invalid';

  /// GoTrue's code for a used, expired or unknown link.
  static const String otpExpiredCode = 'otp_expired';

  /// Parses [uri], or returns null when it is not one of our auth links.
  static AzmAuthDeepLink? parse(Uri uri) {
    if (uri.scheme != scheme || uri.host != host) return null;

    final parameters = <String, String>{
      ...uri.queryParameters,
      ...Uri.splitQueryString(uri.fragment),
    };

    final path = uri.path.endsWith('/') && uri.path.length > 1
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;

    final AzmAuthDeepLinkKind kind;
    switch (path) {
      case confirmPath:
        kind = AzmAuthDeepLinkKind.confirm;
      case resetPath:
        kind = AzmAuthDeepLinkKind.reset;
      case '':
      case '/':
        // `site_url` fallback for a redirect that was not allow-listed.
        kind = parameters['type'] == 'recovery'
            ? AzmAuthDeepLinkKind.reset
            : AzmAuthDeepLinkKind.confirm;
      default:
        return null;
    }

    // S19-F12: the query's `code` only. A `code` or `access_token` in the
    // fragment is not something GoTrue's PKCE redirect produces.
    final carriesSession = uri.queryParameters.containsKey('code');

    // `error_code` is the precise one (`otp_expired`); `error` is the coarse
    // OAuth-style one (`access_denied`). Prefer the precise one.
    var errorCode = parameters['error_code'] ?? parameters['error'];
    if (errorCode == null && !carriesSession) errorCode = linkInvalidCode;

    return AzmAuthDeepLink(
      uri: uri,
      kind: kind,
      parameters: parameters,
      carriesSession: carriesSession && errorCode == null,
      errorCode: errorCode,
    );
  }
}
