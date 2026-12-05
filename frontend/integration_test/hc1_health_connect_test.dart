import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// HC1 on a device (awaiting DV3, RFC-0006 criterion 12): the real
/// `com.azm.fit/health_connect` channel against the phone's Health Connect,
/// on the contract mocks. Needs Android 14+ (or 9–13 with the Health Connect
/// app) and a human at the permission screen:
///
/// ```text
/// flutter test integration_test/hc1_health_connect_test.dart -d <device> \
///   --dart-define=AZM_HEALTH_CONNECT=true
/// ```
///
/// The `AZM-HC1:STEP` marks tell the operator what to do; the
/// `AZM-HC1:SHOT` marks are for screenshots. Health Connect's own test cases
/// (01, 02-01, 02-02, 02-03, 03, 04-01, 04-02, 05, 10), the force-stop
/// replay, the revoked-permission deletion and the crafted `adb shell am
/// start` of the rationale entry are run by hand and recorded in the DV3
/// handoff; this test covers the in-app half.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 4);

  void mark(String kind, String text) {
    // ignore: avoid_print
    print('AZM-HC1:$kind $text');
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('connect, write one workout, remove it and disconnect', (
    tester,
  ) async {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
            healthConnectEnabled: true,
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
      ],
    );
    addTearDown(c.dispose);
    c.read(localeControllerProvider.notifier).select(AzmLocales.english);
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    c.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();

    final port = c.read(healthConnectPortProvider);
    final availability = await port.availability();
    mark('STEP', 'sdk status: ${availability.name}');
    if (availability != HealthConnectAvailability.available) {
      // Test case 01/02-01: the row is hidden or offers the Play Store.
      mark('SHOT', 'settings-${availability.name}');
      await tester.pump(hold);
      return;
    }

    expect(find.byKey(const Key('health-connect-row')), findsOneWidget);
    mark('SHOT', 'settings-off');
    await tester.pump(hold);

    // §C.3: AZM's explanation, then Health Connect's own screen.
    await tap(tester, find.byKey(const Key('health-connect-switch')));
    expect(find.byKey(const Key('health-connect-explanation')), findsOneWidget);
    mark('SHOT', 'explanation');
    await tester.pump(hold);
    mark('STEP', 'allow both permissions on the Health Connect screen');
    await tap(tester, find.byKey(const Key('health-connect-continue')));
    for (var i = 0; i < 60; i++) {
      if (c.read(healthConnectControllerProvider).syncing) break;
      await tester.pump(const Duration(seconds: 1));
    }
    expect(c.read(healthConnectControllerProvider).syncing, isTrue);
    mark('SHOT', 'settings-on');

    // One write through the real channel, then a replay of the same entry.
    final entry = HealthConnectEntry(
      clientSessionId: 'hc1-device-${DateTime.now().millisecondsSinceEpoch}',
      startedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 30)),
      finishedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      activeSeconds: 1500,
      title: 'HC1 device check',
      activeKcal: 82,
      queuedAt: DateTime.now().toUtc(),
    );
    await port.write(entry);
    await port.write(entry);
    mark('STEP', 'check Health Connect: one "HC1 device check", 82 kcal');
    await tester.pump(const Duration(seconds: 10));

    // §F.1: AZM removes only its own records while it holds the permission.
    await port.deleteAllRecords();
    mark('STEP', 'check Health Connect: the AZM session is gone');
    await tester.pump(const Duration(seconds: 10));

    // §C.3 step 7: Disconnect revokes.
    await tap(tester, find.byKey(const Key('health-connect-switch')));
    await tap(
      tester,
      find.byKey(const Key('health-connect-disconnect-confirm')),
    );
    expect(c.read(healthConnectControllerProvider).document.enabled, isFalse);
    mark('SHOT', 'settings-disconnected');
    await tester.pump(hold);
  });
}
