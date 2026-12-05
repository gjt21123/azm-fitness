import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// SD2b on the `azm_api35` emulator: the restyled auth, onboarding and
/// profile/settings screens with the bundled Outfit/Noto Naskh Arabic fonts
/// (RP1, D-043) and Material icons, against the contract mocks (the only
/// backend a mock build can sign into on a device, same constraint SD2a/S13
/// record).
///
/// The pauses are for the host to take screenshots; they are not waits the
/// flow needs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 6);

  ProviderContainer container({bool onboarded = true}) {
    return ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(
          MockBackend(onboarded: onboarded),
        ),
      ],
    );
  }

  testWidgets('auth and onboarding render on the device (Arabic)', (
    tester,
  ) async {
    final c = container(onboarded: false);
    addTearDown(c.dispose);
    c.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await c.read(sessionControllerProvider.notifier).restore(signedIn: false);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    // UI-02: sign-in, restyled with the option-card mode switch.
    // ignore: avoid_print
    print('AZM-SD2b:SHOT auth_ar');
    await tester.pump(hold);

    // UI-03: onboarding, one restyled ONB question per step (SF3c).
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2b:SHOT onboarding_ar');
    await tester.pump(hold);
  });

  testWidgets('the settings hub renders on the device (English)', (
    tester,
  ) async {
    final c = container();
    addTearDown(c.dispose);
    c.read(localeControllerProvider.notifier).select(AzmLocales.english);
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    // UI-15: profile/settings hub (SET-01 merged with SET-03).
    c.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2b:SHOT settings_en');
    await tester.pump(hold);

    // ignore: avoid_print
    print('AZM-SD2b:SHOT done');
    await tester.pump(hold);
  });
}
