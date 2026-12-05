import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// PI2a (PARITY-AUDIT row PI2; RFC-0009 §B.4, §C.3.4; 1.8.0 `p001`,
/// `p003`–`p007`, `p076`, `p081`, `p084`, `p130`, `p131`): Home's quick
/// chips, Recommended, Just for you, Stretch & warm up and Popular goals,
/// a "More" list, the fat-burn topic page and the launch promo, in Arabic
/// RTL and English LTR at 100 % and 200 % on a 360 × 780 dp phone. Rendered
/// on Windows (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
    bool featured = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.backend
      ..freeAccessUntil = DateTime.utc(2099)
      ..homeSections = <Map<String, dynamic>>[
        ...ProgramListingFixtures.homeSectionRows(),
        ...ProgramListingFixtures.curatedHomeSectionRows(),
      ]
      ..topicSections = ProgramListingFixtures.topicSectionRows()
      ..discoverSections = <Map<String, dynamic>>[
        for (final row in ProgramListingFixtures.discoverSectionRows())
          if (featured || row['key'] != 'discover-featured') row,
      ];
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls Home until [key] sits near the top of the screen.
  Future<void> scrollTo(WidgetTester tester, String key) async {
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
    matchesGoldenFile('goldens/pi2_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('PI2a ($l, $s %)', () {
        setUp(() {
          final clock = ManualWorkoutClock();
          h = WorkoutHarness(
            clock: clock,
            backend: MockBackend(clock: () => clock.now()),
            overrides: <Override>[
              launchPromoStoreProvider.overrideWithValue(
                MemoryLaunchPromoStore(),
              ),
            ],
          );
        });
        tearDown(() => h.dispose());

        testWidgets('chips, custom card and Recommended (p004, p130)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'home-chips');
          await shot('home_chips_${l}_$s');
        });

        testWidgets('Just for you and Stretch (p005, p006, p131)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'home-for-you');
          await shot('home_for_you_${l}_$s');
        });

        testWidgets('Popular goals and Explore more (p007, p084)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'home-goals');
          await shot('home_goals_${l}_$s');
        });

        testWidgets('"More" list (p081)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'home-for-you');
          await tester.tap(find.byKey(const Key('home-for-you-more')));
          await tester.pumpAndSettle();
          await shot('more_list_${l}_$s');
        });

        testWidgets('fat-burn topic page (p076)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'home-chips');
          final row = find
              .descendant(
                of: find.byKey(const Key('home-chips-row-0')),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.byKey(const Key('home-chip-fatBurn')),
            120,
            scrollable: row,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('home-chip-fatBurn')));
          await tester.pumpAndSettle();
          await shot('topic_fat_burn_${l}_$s');
        });

        testWidgets('launch promo (p001)', (tester) async {
          await pumpApp(tester, locale, textScale: scale, featured: true);
          await shot('promo_${l}_$s');
        });
      });
    }
  }
}
