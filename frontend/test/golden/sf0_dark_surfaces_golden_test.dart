import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/discover_test_helpers.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// The first goldens this project has ever taken in dark mode.
///
/// DEF-03 (owner field test, 2026-09-10): twenty-five container sites
/// hardcoded `AzmTokens.card` while their text followed the theme, so every
/// card rendered near-white on white for a user whose phone is in dark mode
/// — and nothing caught it, because no test and no golden had rendered any
/// screen under `AzmTheme.dark()`. These five screens are the ones the
/// SF0 brief names; each runs in Arabic RTL and English LTR at 100 % scale,
/// the same viewport the SD2/SD3 goldens use.
///
/// The bodyweight-squat release the mock catalog always carries.
const String _exerciseReleaseId = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';

void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  /// Pumps the routed app in dark mode at the SD2/SD3 golden viewport.
  Future<void> pumpDark(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
    await h.container.read(sessionControllerProvider.notifier).signIn();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.0)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
      reason: 'a "dark" golden that renders light would prove nothing',
    );
  }

  Future<void> goTo(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('home with a weekly goal, dark ($label)', (tester) async {
      await h.enroll();
      await pumpDark(tester, locale);

      await expectLater(
        find.byKey(const Key('home')),
        matchesGoldenFile('goldens/sf0_dark_home_${label}_100.png'),
      );
    });

    testWidgets('settings hub, dark ($label)', (tester) async {
      await pumpDark(tester, locale);
      await goTo(tester, AzmRoutes.profilePath);

      await expectLater(
        find.byType(Scaffold).last,
        matchesGoldenFile('goldens/sf0_dark_settings_${label}_100.png'),
      );
    });

    testWidgets('exercise catalog, dark ($label)', (tester) async {
      await pumpDark(tester, locale);
      await goTo(tester, AzmRoutes.exercisesPath);
      // RP4: the exercise catalog opens from Discover's library entry.
      await scrollDiscoverTo(
        tester,
        find.byKey(const Key('discover-exercise-library')),
      );
      await tester.tap(find.byKey(const Key('discover-exercise-library')));
      await tester.pumpAndSettle();

      await expectLater(
        find.byKey(const Key('catalog-results')),
        matchesGoldenFile('goldens/sf0_dark_exercise_catalog_${label}_100.png'),
      );
    });

    testWidgets('exercise detail, dark ($label)', (tester) async {
      await pumpDark(tester, locale);
      await goTo(tester, '${AzmRoutes.exercisesPath}/$_exerciseReleaseId');

      await expectLater(
        find.byKey(const Key('exercise-detail')),
        matchesGoldenFile('goldens/sf0_dark_exercise_detail_${label}_100.png'),
      );
    });

    testWidgets('program schedule, dark ($label)', (tester) async {
      await h.enroll();
      await pumpDark(tester, locale);
      await goTo(
        tester,
        '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}'
        '/${AzmRoutes.programSchedulePath}',
      );

      await expectLater(
        find.byType(Scaffold).last,
        matchesGoldenFile('goldens/sf0_dark_program_schedule_${label}_100.png'),
      );
    });
  }
}
