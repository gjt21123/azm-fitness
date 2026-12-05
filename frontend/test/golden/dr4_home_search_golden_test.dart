import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr23_challenge_list.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR4 (PARITY-AUDIT-2 X9, row DR4; D-060 Q2/Q8): Home and search at the
/// reference's capture width (425 dp), Arabic RTL and English LTR: Home's
/// top with the carousel (p002), body focus with the suggestion under it
/// (p003, Q8), the blue Create-your-own hero (p004), the Explore banner and
/// the Tell-us box (p007), the challenge list (p016), the streak hero
/// (p011), the search wells and footer (p012/p013), a search list (p014)
/// and the launch promo (p001). Rendered on Windows (`flutter.yml` golden
/// policy); no PNG is committed from Linux.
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
    bool promo = false,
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
        ..discoverSections = <Map<String, dynamic>>[
          for (final row in ProgramListingFixtures.discoverSectionRows())
            if (promo || row['key'] != 'discover-featured') row,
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
  Future<void> scrollHomeTo(
    WidgetTester tester,
    String key, {
    double alignment = 0.02,
  }) async {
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
      alignment: alignment,
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr4_${name}_425.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR4 at 425 dp ($l)', () {
      testWidgets('Home top and carousel (p002)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await shot('home_$l');
      });

      testWidgets('body focus, then the suggestion (p003, Q8)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await scrollHomeTo(tester, 'home-levels');
        await shot('home_body_focus_$l');
      });

      testWidgets('Create-your-own hero (p004)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await scrollHomeTo(tester, 'home-custom-workouts', alignment: 0.3);
        await shot('home_custom_$l');
      });

      testWidgets('Explore banner and Tell-us box (p007)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await scrollHomeTo(tester, 'home-tell-us', alignment: 0.8);
        await shot('home_end_$l');
      });

      for (final tab in <ProgramTab>[
        ProgramTab.all,
        ProgramTab.muscleBuilding,
        ProgramTab.weightLoss,
      ]) {
        testWidgets('challenge list ${tab.name} (p016, p057, p058)', (
          tester,
        ) async {
          await exerciseDr23ChallengeList(
            tester,
            locale,
            tab,
            capture: () => shot(
              tab == ProgramTab.all
                  ? 'challenge_list_$l'
                  : 'challenge_list_${tab.name}_$l',
            ),
          );
        });
      }

      testWidgets('streak hero (p011)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await tap(tester, 'home-streak');
        await shot('streak_$l');
      });

      testWidgets('search wells and footer (p012, p013)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await go(tester, AzmRoutes.homePath);
        await tap(tester, 'home-search');
        await shot('search_browse_$l');
      });

      testWidgets('search list rows (p014)', (tester) async {
        await pumpApp(tester, locale, curated: true);
        await go(tester, AzmRoutes.homePath);
        await tap(tester, 'home-search');
        await tap(tester, 'search-area-fullBody');
        await shot('search_results_$l');
      });

      testWidgets('launch promo (p001)', (tester) async {
        await pumpApp(tester, locale, curated: true, promo: true);
        await shot('promo_$l');
      });
    });
  }
}
