import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/discover_test_helpers.dart';
import '../support/golden_harness.dart';

/// Goldens for the SD3 restyle: Home (TRN-01 `8:2`), the program catalog
/// (TRN-03 `86:43`), the exercise catalog (DSC-01/02 `16:2`/`16:61`) and the
/// history shell (RPT-02 `17:65`). Every golden runs in Arabic RTL and
/// English LTR at 100% and 200% text scale, per the SD3 acceptance
/// criteria. The workout preview, player and completion goldens are left to
/// **SD3b** along with the rest of that screen group (see the SD3 handoff).
void main() {
  setUpAll(loadAzmGoldenFonts);

  // The history shell's calendar reads `nowProvider` for its visible month
  // and "today" cell (see the SDG handoff: it used to call `DateTime.now()`
  // directly, so `sd3_history_shell_*` drifted on every date/month rollover).
  // Pinning it here makes the four history goldens reproducible regardless
  // of the day the suite actually runs on.
  final goldenNow = DateTime(2026, 9, 8, 12);

  ProviderContainer signedInContainer(Locale locale) {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        // SF2: Home's weekly goal now reads `metrics_weekly_goal` (the
        // mock's clock) and rings today's circle (`todayProvider`), so both
        // are pinned to the same instant as the calendar.
        mockBackendProvider.overrideWithValue(
          MockBackend(clock: () => goldenNow),
        ),
        nowProvider.overrideWithValue(goldenNow),
        todayProvider.overrideWithValue(
          DateTime(goldenNow.year, goldenNow.month, goldenNow.day),
        ),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> pumpAtScale(
    WidgetTester tester,
    Widget app,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: app,
      ),
    );
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('home, no enrollment ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final container = signedInContainer(locale);
        addTearDown(container.dispose);
        await container.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('home')),
          matchesGoldenFile('goldens/sd3_home_${localeLabel}_$scaleLabel.png'),
        );
      });

      testWidgets('program catalog ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final container = signedInContainer(locale);
        addTearDown(container.dispose);
        await container.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pumpAndSettle();
        container.read(routerProvider).go(AzmRoutes.programsPath);
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('program-list')),
          matchesGoldenFile(
            'goldens/sd3_program_catalog_${localeLabel}_$scaleLabel.png',
          ),
        );
      });

      testWidgets('exercise catalog ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final container = signedInContainer(locale);
        addTearDown(container.dispose);
        await container.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pumpAndSettle();
        container.read(routerProvider).go(AzmRoutes.exercisesPath);
        await tester.pumpAndSettle();
        // RP4: the exercise catalog opens from Discover's library entry.
        await scrollDiscoverTo(
          tester,
          find.byKey(const Key('discover-exercise-library')),
        );
        await tester.tap(find.byKey(const Key('discover-exercise-library')));
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('catalog-results')),
          matchesGoldenFile(
            'goldens/sd3_exercise_catalog_${localeLabel}_$scaleLabel.png',
          ),
        );
      });

      testWidgets('history shell ($localeLabel, $scaleLabel%)', (tester) async {
        final container = signedInContainer(locale);
        addTearDown(container.dispose);
        await container.read(sessionControllerProvider.notifier).signIn();

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pumpAndSettle();
        container
            .read(routerProvider)
            .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
        await tester.pumpAndSettle();

        await expectLater(
          find.byKey(const Key('history-shell')),
          matchesGoldenFile(
            'goldens/sd3_history_shell_${localeLabel}_$scaleLabel.png',
          ),
        );
      });
    }
  }
}
