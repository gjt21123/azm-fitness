import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// SD2 on the `azm_api35` emulator: the restyled four-tab shell and its
/// Discover/Reports/Settings destinations, against the contract mocks (the
/// only backend a mock build can sign into on a device, per the S13 test
/// this file follows).
///
/// The pauses are for the host to take screenshots; they are not waits the
/// flow needs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 6);

  testWidgets('the four-tab shell renders on the device', (tester) async {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
      ],
    );
    addTearDown(container.dispose);

    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    // تدريبي / Train (Home), the default landing tab.
    expect(find.byType(NavigationBar), findsOneWidget);
    // ignore: avoid_print
    print('AZM-SD2:SHOT home_ar');
    await tester.pump(hold);

    // اكتشف / Discover.
    container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2:SHOT discover_ar');
    await tester.pump(hold);

    // تقارير / Reports.
    container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2:SHOT reports_ar');
    await tester.pump(hold);

    // الإعدادات / Settings.
    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2:SHOT settings_ar');
    await tester.pump(hold);

    // English LTR pass on the same shell.
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    // ignore: avoid_print
    print('AZM-SD2:SHOT home_en');
    await tester.pump(hold);

    // ignore: avoid_print
    print('AZM-SD2:SHOT done');
    await tester.pump(hold);
  });
}
