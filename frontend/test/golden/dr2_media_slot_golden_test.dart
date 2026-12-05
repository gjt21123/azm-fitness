import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR2 (PARITY-AUDIT-2 X1, X4; D-060 Q1): the one light media slot in every
/// stand-in and the image layers in the heroes, at the reference's capture
/// width (425 dp, D-060 Q2), Arabic RTL and English LTR: the preview hero
/// and its exercise rows (p022/p093), the result hero (p107), the
/// programme map hero (p040), Home's challenge carousel (p002) and body-focus rows (p003), the
/// challenge list (p016), Home's
/// Recommended and Just-for-you rows (p004/p005), Discover's banners and
/// rows (p087) and a search list (p014). Rendered on Windows (`flutter.yml`
/// golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  setUp(() {
    final clock = ManualWorkoutClock();
    h = WorkoutHarness(
      clock: clock,
      backend: MockBackend(clock: () => clock.now()),
      overrides: <Override>[
        launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
      ],
    );
  });
  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    bool curated = false,
  }) async {
    useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
    if (curated) {
      h.backend
        ..freeAccessUntil = DateTime.utc(2099)
        ..homeSections = <Map<String, dynamic>>[
          ...ProgramListingFixtures.homeSectionRows(),
          ...ProgramListingFixtures.curatedHomeSectionRows(),
        ]
        ..topicSections = ProgramListingFixtures.topicSectionRows()
        // Without the featured row, so the launch promo (p001) stays shut.
        ..discoverSections = <Map<String, dynamic>>[
          for (final row in ProgramListingFixtures.discoverSectionRows())
            if (row['key'] != 'discover-featured') row,
        ];
    }
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Scrolls Home until [key] sits near the top of the screen.
  Future<void> scrollHomeTo(WidgetTester tester, String key) async {
    final home = find
        .descendant(
          of: find.byKey(const Key('home')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      300,
      scrollable: home,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.byKey(Key(key))),
      alignment: 0.02,
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr2_${name}_425.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR2 at 425 dp ($l)', () {
      testWidgets('preview hero and exercise rows (p022, p093)', (
        tester,
      ) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, workoutPreviewLocation(Fixture.dayTwo));
        await shot('preview_$l');
      });

      testWidgets('result hero (p107)', (tester) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, workoutPreviewLocation(Fixture.dayTwo));
        await tap(tester, 'workout-start');
        for (var i = 0; i < 60; i++) {
          h.clock.advance(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        for (var i = 0; i < 12; i++) {
          final step = h.workout?.currentStep;
          if (step == null || !h.workout!.isRunning) break;
          if (step.isRest) {
            h.controller.skipRest();
          } else {
            await h.controller.skipExercise();
          }
          await tester.pumpAndSettle();
        }
        await h.settle();
        await tester.pumpAndSettle();
        await shot('result_$l');
      });

      testWidgets('programme map hero (p040)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(MockBackend.knownProgramReleaseId),
        );
        await shot('map_$l');
      });

      testWidgets('Home challenge carousel (p002)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await shot('home_$l');
      });

      testWidgets('Home body-focus rows (p003)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await scrollHomeTo(tester, 'home-area-tabs');
        await shot('home_body_focus_$l');
      });

      testWidgets('challenge list (p016)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.programsPath);
        await shot('challenge_list_$l');
      });

      testWidgets('Home Recommended and rows (p004, p005)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await scrollHomeTo(tester, 'home-recommended');
        await shot('home_recommended_$l');
      });

      testWidgets('Discover banners and rows (p087)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.exercisesPath);
        await shot('discover_$l');
      });

      testWidgets('"More" list rows (p014, p081)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await scrollHomeTo(tester, 'home-for-you');
        await tester.tap(find.byKey(const Key('home-for-you-more')));
        await tester.pumpAndSettle();
        await shot('more_list_$l');
      });
    });
  }
}
