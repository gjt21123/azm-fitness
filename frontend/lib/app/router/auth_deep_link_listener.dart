import 'dart:async';

import '../../core/backend/azm_backend.dart';
import '../../core/deeplinks/azm_deep_links.dart';
import '../../core/deeplinks/deep_link_source.dart';

/// Routes incoming `com.azm.fit://auth/*` links to the screen that owns them.
///
/// Establishing the session from the link is the backend's job
/// ([AzmBackend.handleAuthDeepLink]); on Supabase that is
/// `supabase_flutter`'s own deep-link observer, which the app deliberately
/// leaves enabled (`contracts/backend/auth-email.v1.md`, client obligation 3).
/// What that observer cannot do is decide *where* the user should land,
/// because it never exposes the link's path — so this listener parses the same
/// link and drives the router.
///
/// The link is handed to the backend before the navigation so a mock, which
/// resolves it synchronously, has already emitted its event by the time the
/// screen mounts and reads [AzmBackend.lastAuthEvent].
class AuthDeepLinkListener {
  AuthDeepLinkListener({
    required this.source,
    required this.backend,
    required this.navigate,
  });

  final DeepLinkSource source;
  final AzmBackend backend;
  final void Function(String location) navigate;

  StreamSubscription<Uri>? _subscription;

  /// Starts listening. Safe to call more than once; later calls do nothing.
  void start() {
    _subscription ??= source.uriStream.listen(
      (uri) => unawaited(handle(uri)),
      // A malformed link from the OS must never crash the app.
      onError: (Object _, StackTrace _) {},
    );
  }

  /// Handles one link. Exposed for tests and for the listener itself.
  Future<void> handle(Uri uri) async {
    final link = AzmDeepLinks.parse(uri);
    if (link == null) return;
    await backend.handleAuthDeepLink(uri);
    navigate(link.routerLocation);
  }

  void dispose() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
