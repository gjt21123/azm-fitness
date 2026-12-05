/// Runtime configuration for the app shell.
///
/// Mocks are the default backend on every build. A real Supabase connection is
/// opt-in through `--dart-define` and only ever uses the publishable (anon)
/// key; `service_role` and any other secret never exist in this app.
library;

import 'package:flutter/foundation.dart';

/// Which backend implementation the app talks to.
enum BackendMode {
  /// Contract fixtures served in-process. The default for S05.
  mock,

  /// A real Supabase project reached with the publishable (anon) key.
  supabase,
}

/// A release build was given a configuration it must not run with
/// (S19-F13). Thrown before the first frame, so the app stops at launch with
/// this message instead of quietly running on fixtures or plain HTTP.
class AppConfigError extends Error {
  AppConfigError(this.message);

  final String message;

  @override
  String toString() => 'AppConfigError: $message';
}

class AppConfig {
  const AppConfig({
    required this.backendMode,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
    this.healthConnectEnabled = false,
  });

  /// Reads the configuration from compile-time defines.
  ///
  /// `AZM_BACKEND=supabase` plus a URL and a publishable key are all required
  /// before the real client is used. In a debug or profile build anything
  /// missing falls back to mocks, so a misconfigured build cannot silently
  /// point at a live project. A release build refuses instead ([resolve]).
  factory AppConfig.fromEnvironment() {
    const requested = String.fromEnvironment(
      'AZM_BACKEND',
      defaultValue: 'mock',
    );
    const url = String.fromEnvironment('AZM_SUPABASE_URL');
    const key = String.fromEnvironment('AZM_SUPABASE_PUBLISHABLE_KEY');
    const healthConnect = bool.fromEnvironment('AZM_HEALTH_CONNECT');
    const privacyPolicyUrl = String.fromEnvironment('AZM_PRIVACY_POLICY_URL');
    return AppConfig.resolve(
      requestedBackend: requested,
      supabaseUrl: url,
      supabasePublishableKey: key,
      releaseMode: kReleaseMode,
      requestedHealthConnect: healthConnect,
      privacyPolicyUrl: privacyPolicyUrl,
    );
  }

  /// The decision [AppConfig.fromEnvironment] makes, with the defines and
  /// the build mode passed in so a test can exercise a release build.
  ///
  /// In [releaseMode] (S19-F13) the app never falls back to the mock backend
  /// and never talks to a project over plain HTTP: a missing define, or a
  /// URL that is not `https://`, throws [AppConfigError].
  ///
  /// Health Connect (RFC-0006 §H.3, D-047) is off unless
  /// `AZM_HEALTH_CONNECT=true`. A release build also needs the hosted
  /// privacy-policy URL (`AZM_PRIVACY_POLICY_URL`, `https://`, S19-F04): the
  /// rationale activity Health Connect opens must show that policy, so
  /// without it the feature stays off however the flag is set.
  factory AppConfig.resolve({
    required String requestedBackend,
    required String supabaseUrl,
    required String supabasePublishableKey,
    required bool releaseMode,
    bool requestedHealthConnect = false,
    String privacyPolicyUrl = '',
  }) {
    final wantsSupabase =
        requestedBackend == 'supabase' &&
        supabaseUrl.isNotEmpty &&
        supabasePublishableKey.isNotEmpty;

    if (releaseMode) {
      if (!wantsSupabase) {
        throw AppConfigError(
          'A release build needs AZM_BACKEND=supabase, AZM_SUPABASE_URL and '
          'AZM_SUPABASE_PUBLISHABLE_KEY (--dart-define-from-file=config/'
          '<environment>.json). It never falls back to the mock backend.',
        );
      }
      final uri = Uri.tryParse(supabaseUrl);
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        throw AppConfigError(
          'A release build needs an https:// AZM_SUPABASE_URL; '
          '"$supabaseUrl" is not one.',
        );
      }
    }

    final policy = Uri.tryParse(privacyPolicyUrl);
    final hasPolicy =
        policy != null && policy.scheme == 'https' && policy.host.isNotEmpty;

    return AppConfig(
      backendMode: wantsSupabase ? BackendMode.supabase : BackendMode.mock,
      supabaseUrl: supabaseUrl,
      supabasePublishableKey: supabasePublishableKey,
      healthConnectEnabled:
          requestedHealthConnect && (!releaseMode || hasPolicy),
    );
  }

  final BackendMode backendMode;
  final String supabaseUrl;
  final String supabasePublishableKey;

  /// The `AZM_HEALTH_CONNECT` feature flag (RFC-0006 §H.3): false hides
  /// every Health Connect row and writes nothing.
  final bool healthConnectEnabled;

  bool get usesMocks => backendMode == BackendMode.mock;

  /// Page size for `range` reads. The contract caps a client page at 50.
  static const int catalogPageSize = 20;
  static const int maxCatalogPageSize = 50;

  /// Signed URLs for `exercise-media` default to 60 minutes and are never
  /// persisted (data access contract v1).
  static const Duration signedUrlTtl = Duration(minutes: 60);

  /// Catalog search runs on the server since S12, so keystrokes are coalesced
  /// into one request instead of one round trip per character.
  static const Duration searchDebounce = Duration(milliseconds: 300);
}
