import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/presentation/settings_screens.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_body_metrics.dart';
import '../support/golden_harness.dart';

/// PF5 (D-056): the Report with nothing logged and no weight log kept
/// (p114/p115: zeros, "--", the empty chart and scale), the empty weight
/// sheet over the whole app (p116: 75.0 kg, grey Cancel) and the language
/// dialog (p128), in both locales. Rendered on Windows (golden policy in
/// `.github/workflows/flutter.yml`).
void main() {
  setUpAll(loadAzmGoldenFonts);

  final goldenNow = DateTime(2026, 10, 20, 12);

  Future<ProviderContainer> pumpAt(
    WidgetTester tester,
    Locale locale,
    String location, {
    required List<Override> body,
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
        ...body,
      ],
    );
    addTearDown(scope.dispose);
    scope.read(localeControllerProvider.notifier).select(locale);
    await scope.read(sessionControllerProvider.notifier).signIn();
    tester.view.physicalSize = const Size(1080, 5400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: scope, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    scope.read(routerProvider).go(location);
    await tester.pumpAndSettle();
    return scope;
  }

  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;

    testWidgets('report, nothing logged, weight log not kept ($lang)', (
      tester,
    ) async {
      await pumpAt(
        tester,
        locale,
        AzmRoutes.progressPath,
        body: <Override>[
          bodyMetricsAccessProvider.overrideWithValue(BodyMetricsAccess.device),
        ],
      );
      await expectLater(
        find.byType(Scaffold).last,
        matchesGoldenFile('goldens/pf5_report_empty_${lang}_100.png'),
      );
    });

    testWidgets('empty weight sheet over the app ($lang)', (tester) async {
      await pumpAt(
        tester,
        locale,
        AzmRoutes.progressPath,
        body: <Override>[
          bodyMetricsSourceProvider.overrideWithValue(
            FakeBodyMetricsSource(heightCm: 175),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/pf5_weight_sheet_empty_${lang}_100.png'),
      );
    });

    testWidgets('language dialog ($lang)', (tester) async {
      await pumpAt(
        tester,
        locale,
        AzmRoutes.profilePath,
        body: const <Override>[],
      );
      unawaited(showLanguageDialog(tester.element(find.byType(Scaffold).last)));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/pf5_language_dialog_${lang}_100.png'),
      );
    });
  }
}
