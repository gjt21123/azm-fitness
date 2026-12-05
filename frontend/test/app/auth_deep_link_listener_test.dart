import 'package:azm_app/app/router/auth_deep_link_listener.dart';
import 'package:azm_app/core/deeplinks/azm_deep_links.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_deep_link_source.dart';

/// The listener is the only thing that knows *where* an auth deep link should
/// land: `supabase_flutter`'s own observer establishes the session but never
/// exposes the link's path.
void main() {
  const email = 'sara@example.com';
  const password = 'correct-horse-battery';

  late FakeDeepLinkSource links;
  late MockBackend backend;
  late List<String> visited;
  late AuthDeepLinkListener listener;

  setUp(() {
    links = FakeDeepLinkSource();
    backend = MockBackend();
    visited = <String>[];
    listener = AuthDeepLinkListener(
      source: links,
      backend: backend,
      navigate: visited.add,
    )..start();
  });

  tearDown(() {
    listener.dispose();
    links.dispose();
  });

  test('a confirmation link establishes the session, then routes', () async {
    await backend.signUpWithPassword(email: email, password: password);

    await listener.handle(backend.confirmationLinkFor(email));

    expect(visited, <String>['/auth/confirm']);
    expect(backend.lastAuthEvent!.hasSession, isTrue);
  });

  test('an expired link routes with the error code and no session', () async {
    await listener.handle(
      Uri.parse(
        '${AzmDeepLinks.confirm}#error=access_denied&error_code=otp_expired',
      ),
    );

    expect(visited, <String>['/auth/confirm?error_code=otp_expired']);
    expect(backend.lastAuthEvent, isNull);
  });

  test('a recovery link routes to the reset screen', () async {
    await backend.signUpWithPassword(email: email, password: password);
    await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));
    await backend.signOut();
    await backend.requestPasswordReset(email: email);

    await listener.handle(backend.passwordResetLinkFor(email));

    expect(visited, <String>['/auth/reset']);
  });

  test('a link the app does not own is ignored entirely', () async {
    await listener.handle(Uri.parse('https://example.com/auth/confirm'));
    expect(visited, isEmpty);
  });

  test('links arriving from the OS stream are handled', () async {
    links.emit(
      Uri.parse(
        '${AzmDeepLinks.reset}#error=access_denied&error_code=otp_expired',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(visited, <String>['/auth/reset?error_code=otp_expired']);
  });
}
