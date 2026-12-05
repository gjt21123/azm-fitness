import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/e2e_support.dart';

/// DEF-04 on the device, against the development project.
///
/// Two phases in two processes, like the S15 pair. The host runs phase A,
/// which signs in with the password grant and leaves the session in
/// `supabase_flutter`'s device store, then runs phase B in a **fresh
/// process** with `--dart-define=AZM_E2E_EXPECT_RESTORED=true` and, crucially,
/// without `flutter test`'s default uninstall (`--no-uninstall`), which would
/// take the device store with it.
///
/// Phase B is the whole point: it initialises Supabase exactly as
/// `bootstrap.dart` does, calls `SessionController.restore()` with **no**
/// `signedIn:` override and no password fallback, and asserts the router
/// lands on Home. Before SF0 it fails — `restore()` read `lastAuthEvent`,
/// which is null until gotrue's `ReplaySubject` replays `initialSession` one
/// microtask later, so the app decided "signed out" and redirected to
/// `/auth` on every cold start.
///
///   Phase A: flutter test integration_test/cold_restart_session_test.dart \
///              -d emulator-5554 --no-uninstall \
///              --dart-define-from-file=config/development.json \
///              --dart-define=AZM_E2E_EMAIL=… --dart-define=AZM_E2E_PASSWORD=… \
///              --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B and AZM_E2E_EXPECT_RESTORED=true
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  testWidgets('phase A: sign in and leave the session on the device', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    final env = E2eEnv.fromEnvironment();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);

    // Onboarding runs here when the account is new, so phase B meets a
    // profile that is already onboarded and can assert a Home redirect.
    await signInAndOnboard(container, env);
    expect(container.read(sessionControllerProvider).isSignedIn, isTrue);
    expect(container.read(sessionControllerProvider).isOnboarded, isTrue);
    expect(
      Supabase.instance.client.auth.currentSession,
      isNotNull,
      reason: 'phase B has nothing to restore unless this run left a session',
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.homePath);
    mark('PHASE-A-SIGNED-IN');
  });

  testWidgets(
    'phase B: a cold start restores the session without credentials',
    (tester) async {
      if (phase != 'B') {
        mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
        return;
      }
      // Deliberately no `E2eEnv.fromEnvironment()` password use below: this
      // phase must land on Home from the device store alone.
      final container = await bootstrapForE2e();
      addTearDown(container.dispose);

      // What `bootstrap.dart` does, in the same order, in a fresh process.
      final session = container.read(sessionControllerProvider.notifier);
      await session.restore();

      expect(
        container.read(sessionControllerProvider).isSignedIn,
        isTrue,
        reason:
            'the session phase A left on the device must survive a cold start; '
            'this is DEF-04',
      );
      expect(container.read(sessionControllerProvider).isOnboarded, isTrue);
      expect(
        container.read(backendProvider).hasCurrentSession,
        isTrue,
        reason: 'the backend must answer the question restore() asks it',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();

      expect(
        locationOf(container),
        AzmRoutes.homePath,
        reason: 'the router sent every relaunch to /auth before SF0',
      );
      mark('PHASE-B-RESTORED');
    },
  );
}
