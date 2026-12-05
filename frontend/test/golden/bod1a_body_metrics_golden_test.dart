import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart' as device;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// BOD1a (RFC-0007 A1, D-057): a guest's Report with the weight and height
/// kept on this phone, and the sheet a withdrawn health notice opens instead
/// of the ruler, in both locales at 100 % and 200 %. Rendered on Windows
/// (golden policy in `.github/workflows/flutter.yml`).
void main() {
  setUpAll(loadAzmGoldenFonts);

  final goldenNow = DateTime(2026, 10, 20, 12);

  Future<void> pumpReport(
    WidgetTester tester,
    Locale locale, {
    required BodyMetricsAccess access,
    required double scale,
    device.BodyMetrics? kept,
  }) async {
    final scope = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(
          MockBackend(clock: () => goldenNow.toUtc()),
        ),
        nowProvider.overrideWithValue(goldenNow),
        bodyMetricsClockProvider.overrideWithValue(() => goldenNow),
        bodyMetricsAccessProvider.overrideWithValue(access),
        bodyMetricsStoreProvider.overrideWithValue(
          InMemoryBodyMetricsStore(kept),
        ),
      ],
    );
    addTearDown(scope.dispose);
    scope.read(localeControllerProvider.notifier).select(locale);
    await scope.read(sessionControllerProvider.notifier).signIn();
    tester.view.physicalSize = const Size(1080, 5400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    scope.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;
    for (final scale in <double>[1, 2]) {
      final pct = scale == 1 ? '100' : '200';

      testWidgets('guest report with values on this phone ($lang, $pct%)', (
        tester,
      ) async {
        await pumpReport(
          tester,
          locale,
          access: BodyMetricsAccess.device,
          scale: scale,
          kept: device.BodyMetrics(
            weightKg: 72.5,
            heightCm: 175,
            weightRecordedAt: goldenNow.toUtc(),
          ),
        );
        await expectLater(
          find.byType(Scaffold).last,
          matchesGoldenFile('goldens/bod1a_report_guest_${lang}_$pct.png'),
        );
      });

      testWidgets('recording stopped sheet ($lang, $pct%)', (tester) async {
        await pumpReport(
          tester,
          locale,
          access: BodyMetricsAccess.notRecording,
          scale: scale,
        );
        await tester.tap(find.byKey(const Key('report-weight-log')));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/bod1a_recording_stopped_${lang}_$pct.png'),
        );
      });
    }
  }
}
