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

/// HC2 on a device (awaiting DV3, RFC-0006 A1 criterion 13): weight and
/// height through the real `com.azm.fit/health_connect` channel against the
/// phone's Health Connect, on the contract mocks. Needs Android 14+ (or 9–13
/// with the Health Connect app) and a human at the permission screen and in
/// the Health Connect app:
///
/// ```text
/// flutter test integration_test/hc2_health_connect_body_test.dart -d <device> \
///   --dart-define=AZM_HEALTH_CONNECT=true
/// ```
///
/// The `AZM-HC2:STEP` marks tell the operator what to do; the
/// `AZM-HC2:SHOT` marks are for screenshots. Steps: grant all six (then
/// again with a partial set, by hand); a weight entered in the Health
/// Connect app appears after resume; AZM's own write does not come back;
/// deleting it in Health Connect clears the AZM day; Disconnect and SET-12
/// with weight and height are recorded by hand in the DV3 handoff.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 4);

  void mark(String kind, String text) {
    // ignore: avoid_print
    print('AZM-HC2:$kind $text');
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('six permissions, a body write, an import and its deletion', (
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
    final controller = c.read(healthConnectControllerProvider.notifier);
    if (await port.availability() != HealthConnectAvailability.available) {
      mark('STEP', 'Health Connect is not available on this phone');
      return;
    }

    // §C.2: one screen for all six, after AZM's updated explanation.
    await tap(tester, find.byKey(const Key('health-connect-switch')));
    expect(find.byKey(const Key('health-connect-explanation')), findsOneWidget);
    mark('SHOT', 'explanation-hc2');
    await tester.pump(hold);
    mark('STEP', 'allow all six permissions on the Health Connect screen');
    await tap(tester, find.byKey(const Key('health-connect-continue')));
    for (var i = 0; i < 60; i++) {
      if (c.read(healthConnectControllerProvider).syncing) break;
      await tester.pump(const Duration(seconds: 1));
    }
    final state = c.read(healthConnectControllerProvider);
    expect(state.syncing, isTrue);
    expect(state.granted, HealthConnectPermissions.all);
    mark('SHOT', 'settings-on-workouts-weight-height');

    // §D.1: a weight AZM saves, written twice (the second is ignored).
    final now = DateTime.now();
    final today = healthConnectLocalDate(now);
    final entry = HealthConnectBodyEntry(
      kind: HealthConnectOutboxKind.weight,
      type: HealthConnectBodyType.weight,
      localDate: today,
      time: now.toUtc(),
      version: now.millisecondsSinceEpoch,
      queuedAt: now.toUtc(),
      value: 72.35,
    );
    await port.insertBody(entry);
    await port.insertBody(entry);
    mark('STEP', 'check Health Connect: one AZM weight of 72.35 kg today');
    await tester.pump(const Duration(seconds: 10));

    // §C.4: AZM's own record never comes back as an import.
    final own = await port.readWeights(
      since: now.subtract(const Duration(days: 1)),
    );
    expect(own.where((r) => r.origin == azmApplicationId), isEmpty);

    // §C.3/§E: a weight another source saves is imported after resume.
    mark(
      'STEP',
      'in the Health Connect app, add a weight of 80.4 kg for yesterday, '
          'then come back to AZM within 60 seconds',
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
      if (c
          .read(healthConnectControllerProvider)
          .document
          .importedDays
          .isNotEmpty) {
        break;
      }
    }
    await controller.refresh();
    final imported = c.read(healthConnectControllerProvider).document;
    expect(imported.importedDays, isNotEmpty);
    mark('SHOT', 'imported-weight');

    // §E.2: deleting it in Health Connect clears the AZM day.
    mark(
      'STEP',
      'in the Health Connect app, delete that 80.4 kg weight, then come back '
          'within 60 seconds',
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
      await controller.refresh();
      if (c
          .read(healthConnectControllerProvider)
          .document
          .importedDays
          .isEmpty) {
        break;
      }
    }
    mark('STEP', 'record whether the AZM day was cleared (HC2-F01: account)');

    // §D.1 removal, then clean up AZM's own records.
    await port.deleteBodyByClientId(
      HealthConnectBodyType.weight,
      entry.clientRecordId,
    );
    mark('STEP', 'check Health Connect: the AZM weight is gone');
    await tester.pump(hold);
    await controller.disconnect(removeRecords: true);
    mark('SHOT', 'settings-after-disconnect');
  });
}
