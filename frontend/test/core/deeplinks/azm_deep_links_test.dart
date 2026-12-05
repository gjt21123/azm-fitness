import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/core/deeplinks/azm_deep_links.dart';
import 'package:flutter_test/flutter_test.dart';

/// The link shapes `contracts/backend/auth-email.v1.md` documents, parsed the
/// way the app receives them from the OS.
void main() {
  test('the canonical links match the applied config.toml allow-list', () {
    expect(AzmDeepLinks.base, 'com.azm.fit://auth');
    expect(AzmDeepLinks.confirm, 'com.azm.fit://auth/confirm');
    expect(AzmDeepLinks.reset, 'com.azm.fit://auth/reset');
  });

  test('a PKCE confirmation redirect carries a session', () {
    final link = AzmDeepLinks.parse(
      Uri.parse('${AzmDeepLinks.confirm}?code=pkce-code-123'),
    )!;

    expect(link.kind, AzmAuthDeepLinkKind.confirm);
    expect(link.carriesSession, isTrue);
    expect(link.isError, isFalse);
    expect(link.routerLocation, AzmRoutes.authConfirmPath);
  });

  // S19-F12: gotrue 2.27.2 installs a fragment `access_token` even under
  // PKCE, so an implicit-flow link must never reach `getSessionFromUrl`.
  test('an implicit-flow fragment is refused, not exchanged', () {
    final link = AzmDeepLinks.parse(
      Uri.parse(
        '${AzmDeepLinks.reset}#access_token=abc&refresh_token=def'
        '&expires_in=3600&token_type=bearer&type=recovery',
      ),
    )!;

    expect(link.kind, AzmAuthDeepLinkKind.reset);
    expect(link.carriesSession, isFalse);
    expect(link.errorCode, AzmDeepLinks.linkInvalidCode);
    expect(link.routerLocation, '/auth/reset?error_code=link_invalid');
  });

  test('a `code` only in the fragment is refused too', () {
    final link = AzmDeepLinks.parse(
      Uri.parse('${AzmDeepLinks.confirm}#code=pkce-code-123'),
    )!;

    expect(link.carriesSession, isFalse);
    expect(link.errorCode, AzmDeepLinks.linkInvalidCode);
  });

  test('an expired link becomes an error_code query parameter', () {
    final link = AzmDeepLinks.parse(
      Uri.parse(
        '${AzmDeepLinks.confirm}#error=access_denied&error_code=otp_expired'
        '&error_description=Email+link+is+invalid+or+has+expired&sb=',
      ),
    )!;

    expect(link.isError, isTrue);
    expect(link.errorCode, AzmDeepLinks.otpExpiredCode);
    expect(link.carriesSession, isFalse);
    expect(link.routerLocation, '/auth/confirm?error_code=otp_expired');
  });

  test('a coarse `error` without `error_code` still routes as an error', () {
    final link = AzmDeepLinks.parse(
      Uri.parse('${AzmDeepLinks.reset}#error=access_denied'),
    )!;

    expect(link.errorCode, 'access_denied');
    expect(link.routerLocation, '/auth/reset?error_code=access_denied');
  });

  test('a link carrying nothing is invalid rather than a wait', () {
    final link = AzmDeepLinks.parse(Uri.parse(AzmDeepLinks.reset))!;

    expect(link.errorCode, AzmDeepLinks.linkInvalidCode);
    expect(link.carriesSession, isFalse);
  });

  group('site_url fallback for a redirect outside the allow-list', () {
    test('a recovery fragment resolves to the reset screen, refused', () {
      final link = AzmDeepLinks.parse(
        Uri.parse('${AzmDeepLinks.base}/#access_token=abc&type=recovery'),
      )!;

      expect(link.kind, AzmAuthDeepLinkKind.reset);
      expect(link.carriesSession, isFalse);
      expect(link.errorCode, AzmDeepLinks.linkInvalidCode);
    });

    test('a PKCE recovery code resolves to the reset screen', () {
      final link = AzmDeepLinks.parse(
        Uri.parse('${AzmDeepLinks.base}?code=pkce-code-123&type=recovery'),
      )!;

      expect(link.kind, AzmAuthDeepLinkKind.reset);
      expect(link.carriesSession, isTrue);
    });

    test('anything else resolves to the confirmation screen', () {
      final link = AzmDeepLinks.parse(
        Uri.parse('${AzmDeepLinks.base}?code=pkce-code-123'),
      )!;

      expect(link.kind, AzmAuthDeepLinkKind.confirm);
      expect(link.carriesSession, isTrue);
    });
  });

  test('links the app does not own are rejected', () {
    expect(
      AzmDeepLinks.parse(Uri.parse('https://azm.fit/auth/confirm')),
      isNull,
    );
    expect(AzmDeepLinks.parse(Uri.parse('com.azm.fit://profile/edit')), isNull);
    expect(AzmDeepLinks.parse(Uri.parse('com.azm.fit://auth/unknown')), isNull);
  });
}
