import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// BEP1c on the device, on contract mocks (RFC-0007 §I.2, D-049): a
/// permanent account with the health notice logs its weight on the Report
/// into the mock's `body_measurements` (one row per day), sees History's
/// time and calorie estimate (Q-5) and the streak screen's server best, in
/// Arabic RTL and English LTR. The live leg against development (the real
/// PostgREST upsert, `201`/`200`) is the coordinator's follow-up.
///
///   flutter test integration_test/bep1c_parity_client_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('BEP1c weight to the account, history calories, best streak '
        '($code)', (tester) async {
      final backend = MockBackend();
      final now = DateTime.now().toUtc();
      await backend.startFreeWorkout(
        clientSessionId: 'bep1c-device',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      await backend.completeWorkout(
        clientSessionId: 'bep1c-device',
        finishedAt: now.subtract(const Duration(minutes: 10)),
        activeDurationSeconds: 900,
      );
      final container = ProviderContainer(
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
      addTearDown(container.dispose);
      container.read(localeControllerProvider.notifier).select(locale);
      await container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      await container.read(healthNoticeInForceProvider.future);
      expect(
        container.read(bodyMetricsAccessProvider),
        BodyMetricsAccess.server,
      );

      // Report: the cards show for the account; log today's weight.
      container.read(routerProvider).go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      await shot(tester, 'bep1c-report-$code');
      final log = find.byKey(const Key('report-weight-log'));
      await tester.scrollUntilVisible(log, 200);
      await tester.tap(log);
      await tester.pumpAndSettle();
      await shot(tester, 'bep1c-weight-sheet-$code');
      await tester.tap(find.byKey(const Key('body-metric-save')));
      await tester.pumpAndSettle();
      expect(backend.bodyMeasurementRows, hasLength(1));
      await shot(tester, 'bep1c-report-logged-$code');

      // History: the active time and the estimate from today's weight.
      container
          .read(routerProvider)
          .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      final session = (await backend.fetchSessionHistory()).single;
      expect(find.byKey(Key('history-kcal-${session.id}')), findsOneWidget);
      await shot(tester, 'bep1c-history-$code');

      // Home's streak screen: the best streak from metrics_best_streak().
      container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-streak-best')), findsOneWidget);
      await shot(tester, 'bep1c-streak-$code');
    });
  }
}
