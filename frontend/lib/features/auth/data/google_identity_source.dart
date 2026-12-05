import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/mocks/mock_backend.dart';
import '../domain/auth_failure.dart';

/// The Google ID token (and access token when Google hands one over without a
/// second prompt) that Supabase verifies for `linkIdentityWithIdToken` and
/// `signInWithIdToken` (`contracts/backend/auth-guest.v1.md`).
class GoogleCredential {
  const GoogleCredential({required this.idToken, this.accessToken});

  final String idToken;
  final String? accessToken;
}

/// Where the app gets a Google credential from.
///
/// Google is behind configuration (ADR-0008 §4): a build without
/// `AZM_GOOGLE_WEB_CLIENT_ID` is [isConfigured] false and every screen hides
/// its Google button, so nothing about Google is visible until the owner's
/// OAuth setup exists. The ID is not a secret; the client secret lives only on
/// the server (`docs/runbooks/GUEST_ACCOUNTS.md` §5).
abstract interface class GoogleIdentitySource {
  bool get isConfigured;

  /// Shows Google's account picker. Throws `AuthFailure`:
  /// `AuthFailureReason.cancelled` when the user closes it,
  /// `AuthFailureReason.providerDisabled` when this build has no client ID.
  Future<GoogleCredential> obtainCredential();
}

/// No client ID in this build.
class UnconfiguredGoogleIdentitySource implements GoogleIdentitySource {
  const UnconfiguredGoogleIdentitySource();

  @override
  bool get isConfigured => false;

  @override
  Future<GoogleCredential> obtainCredential() => Future<GoogleCredential>.error(
    const AuthFailure(AuthFailureReason.providerDisabled),
  );
}

/// The mock build's Google: always [email], so the linking and conflict flows
/// can be driven on mocks. Only used when `MockBackend.googleEnabled` is on.
class MockGoogleIdentitySource implements GoogleIdentitySource {
  const MockGoogleIdentitySource({this.email = 'guest.google@example.test'});

  final String email;

  @override
  bool get isConfigured => true;

  @override
  Future<GoogleCredential> obtainCredential() async =>
      GoogleCredential(idToken: MockBackend.googleIdTokenFor(email));
}

/// The real `google_sign_in` 7.x flow on Android (Credential Manager).
class PluginGoogleIdentitySource implements GoogleIdentitySource {
  PluginGoogleIdentitySource({required this.webClientId});

  /// The OAuth **Web** client ID, passed as `serverClientId` so the ID
  /// token's audience is the one Supabase checks.
  final String webClientId;

  Future<void>? _initialized;

  @override
  bool get isConfigured => true;

  @override
  Future<GoogleCredential> obtainCredential() async {
    final signIn = GoogleSignIn.instance;
    await (_initialized ??= signIn.initialize(serverClientId: webClientId));
    try {
      final account = await signIn.authenticate(
        scopeHint: const <String>['email'],
      );
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure(AuthFailureReason.unknown);
      }
      // Never prompts a second time: null when the scope needs consent.
      final authorization = await account.authorizationClient
          .authorizationForScopes(const <String>['email']);
      return GoogleCredential(
        idToken: idToken,
        accessToken: authorization?.accessToken,
      );
    } on GoogleSignInException catch (error) {
      throw AuthFailure(switch (error.code) {
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted => AuthFailureReason.cancelled,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError ||
        GoogleSignInExceptionCode.uiUnavailable =>
          AuthFailureReason.providerDisabled,
        _ => AuthFailureReason.unknown,
      }, cause: error);
    }
  }
}

/// The OAuth Web client ID this build was given, or empty.
const String googleWebClientId = String.fromEnvironment(
  'AZM_GOOGLE_WEB_CLIENT_ID',
);

final googleIdentitySourceProvider = Provider<GoogleIdentitySource>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.usesMocks) {
    return ref.watch(mockBackendProvider).googleEnabled
        ? const MockGoogleIdentitySource()
        : const UnconfiguredGoogleIdentitySource();
  }
  if (googleWebClientId.isEmpty) {
    return const UnconfiguredGoogleIdentitySource();
  }
  return PluginGoogleIdentitySource(webClientId: googleWebClientId);
});
