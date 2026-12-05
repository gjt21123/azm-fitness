import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/domain/auth_event.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// DEF-04 (owner field test, 2026-09-10): a signed-in user was sent back to
/// `/auth` on every cold start.
///
/// `SessionController.restore()` used to read `AzmBackend.lastAuthEvent`
/// synchronously. On Supabase that value is null at the moment
/// `bootstrap.dart` asks: gotrue 2.27.2 backs `onAuthStateChange` with a
/// `ReplaySubject` that `Supabase.initialize` has already fired
/// `initialSession` into, and the replay reaches `SupabaseBackend`'s listener
/// one microtask *later*. The restored session existed; nothing had announced
/// it yet.
///
/// [_RestoredBackend] is exactly that state — a live session, no delivered
/// event — and is the regression guard: it fails against the pre-SF0
/// `restore()` and passes against the one that asks
/// `AzmBackend.hasCurrentSession`.
class _RestoredBackend extends MockBackend {
  @override
  bool get hasCurrentSession => true;

  /// Nothing has been delivered on [authEvents] yet, exactly as on a cold
  /// start before the replayed `initialSession` lands.
  @override
  AuthEvent? get lastAuthEvent => null;
}

/// The opposite corner: no session at all, and no event either.
class _SignedOutBackend extends MockBackend {
  @override
  bool get hasCurrentSession => false;

  @override
  AuthEvent? get lastAuthEvent => null;
}

void main() {
  ProviderContainer containerWith(MockBackend backend) {
    return ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
      ],
    );
  }

  test(
    'restore() trusts the live session, not the last delivered event',
    () async {
      final container = containerWith(_RestoredBackend());
      addTearDown(container.dispose);

      await container.read(sessionControllerProvider.notifier).restore();

      final session = container.read(sessionControllerProvider);
      expect(
        session.isSignedIn,
        isTrue,
        reason:
            'a session that exists but has not been announced yet must still '
            'restore; reading lastAuthEvent here was DEF-04',
      );
      expect(session.profile, isNotNull);
    },
  );

  test('restore() opens signed out when there is no session', () async {
    final container = containerWith(_SignedOutBackend());
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).restore();

    expect(container.read(sessionControllerProvider).isSignedIn, isFalse);
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.signedOut,
    );
  });

  test('a plain mock backend still opens signed out', () async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).restore();

    expect(container.read(sessionControllerProvider).isSignedIn, isFalse);
  });

  test('the mock reports a session once one is opened', () async {
    final backend = MockBackend();
    final container = containerWith(backend);
    addTearDown(container.dispose);

    expect(backend.hasCurrentSession, isFalse);
    await backend.signUpWithPassword(
      email: 'restore@azm.app',
      password: 'Password!1',
    );
    // The emailed confirmation link both confirms the account and opens the
    // session, exactly as GoTrue does.
    await backend.handleAuthDeepLink(
      backend.confirmationLinkFor('restore@azm.app'),
    );
    expect(backend.hasCurrentSession, isTrue);

    // A *second* container over the same backend is "the app restarted with
    // the session still on the device".
    final restarted = containerWith(backend);
    addTearDown(restarted.dispose);
    await restarted.read(sessionControllerProvider.notifier).restore();
    expect(restarted.read(sessionControllerProvider).isSignedIn, isTrue);

    await backend.signOut();
    expect(backend.hasCurrentSession, isFalse);
  });

  test('an explicit signedIn override still wins', () async {
    final container = containerWith(_RestoredBackend());
    addTearDown(container.dispose);

    await container
        .read(sessionControllerProvider.notifier)
        .restore(signedIn: false);

    expect(container.read(sessionControllerProvider).isSignedIn, isFalse);
  });
}
