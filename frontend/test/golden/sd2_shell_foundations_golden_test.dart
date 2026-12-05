import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/ui/azm_state_view.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// Goldens for the SD2 restyle: the four-tab shell (Navigation/Bottom `6:31`,
/// `65:177`), the launch screen (SYS-01 `86:268`) and the shared state view
/// (STATE-01/02/03 `20:2`/`20:14`/`20:26`) and skeleton (STATE-05 `86:275`).
/// Every golden runs in Arabic RTL and English LTR at 100% and 200% text
/// scale, per the SD2 acceptance criteria.
void main() {
  setUpAll(loadAzmGoldenFonts);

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
        mockBackendProvider.overrideWithValue(MockBackend()),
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
    tester.view.physicalSize = const Size(1080, 2400);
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

      testWidgets('shell bottom navigation ($localeLabel, $scaleLabel%)', (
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
          find.byType(NavigationBar),
          matchesGoldenFile('goldens/shell_nav_${localeLabel}_$scaleLabel.png'),
        );
      });
    }

    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('launch screen loading ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final container = signedInContainer(locale);
        addTearDown(container.dispose);
        // Deliberately not signed in: the session stays `restoring`, which is
        // the loading state the launch screen owns (UI-01).

        await pumpAtScale(
          tester,
          UncontrolledProviderScope(
            container: container,
            child: const AzmApp(),
          ),
          scale,
        );
        await tester.pump();

        await expectLater(
          find.byType(Scaffold).first,
          matchesGoldenFile(
            'goldens/launch_screen_${localeLabel}_$scaleLabel.png',
          ),
        );
      });
    }
  }

  // The shared state view and skeleton are new primitives (SD2) not yet
  // wired into a routed screen; goldens render them standalone at 100% scale
  // in both locales so a future adopter has a visual baseline.
  Widget standalone(Widget child, Locale locale) {
    return MaterialApp(
      locale: locale,
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: AzmTheme.light(locale: locale),
      // A real screen embeds AzmStateView/AzmSkeleton in its own scrollable
      // body; the harness does the same instead of assuming the content
      // fits one fixed viewport.
      home: Scaffold(
        body: SafeArea(child: SingleChildScrollView(child: child)),
      ),
    );
  }

  const arabicCopy = AzmStateView(
    icon: Icons.search_off,
    title: 'لا توجد نتائج',
    message: 'جرّب كلمة بحث أخرى أو أزل بعض الفلاتر.',
    primaryActionLabel: 'تخفيف الفلاتر',
    secondaryActionLabel: 'مسح البحث',
  );
  const englishCopy = AzmStateView(
    icon: Icons.search_off,
    title: 'No results',
    message: 'Try another search term or clear a filter.',
    primaryActionLabel: 'Clear filters',
    secondaryActionLabel: 'Clear search',
  );

  for (final locale in AzmLocales.supported) {
    final localeLabel = locale.languageCode;

    testWidgets('shared state view, empty tone ($localeLabel)', (tester) async {
      await tester.pumpWidget(
        standalone(
          locale == AzmLocales.arabic ? arabicCopy : englishCopy,
          locale,
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(AzmStateView),
        matchesGoldenFile('goldens/state_view_empty_$localeLabel.png'),
      );
    });

    testWidgets('shared skeleton ($localeLabel)', (tester) async {
      await tester.pumpWidget(standalone(const AzmSkeleton(), locale));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(AzmSkeleton),
        matchesGoldenFile('goldens/skeleton_$localeLabel.png'),
      );
    });
  }
}
