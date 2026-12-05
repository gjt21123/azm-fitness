import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/program_listing_row.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/content_section.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/home/application/home_curation.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/search/presentation/search_screen.dart';
import 'package:azm_app/core/ui/azm_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/workout_test_harness.dart';

FreeWorkoutListing _listing(
  String slug, {
  int seconds = 900,
  Set<WorkoutTopic> topics = const <WorkoutTopic>{},
}) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: WorkoutFocus.core,
  difficulty: ExerciseDifficulty.beginner,
  sortOrder: 1,
  slug: slug,
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: seconds,
  title: slug,
  topics: topics,
);

ContentSection _section(
  String key,
  SectionLayout layout, {
  String? id,
  String? parent,
  List<String> workouts = const <String>[],
  int sortOrder = 1,
}) => ContentSection(
  id: id ?? key,
  key: key,
  layout: layout,
  sortOrder: sortOrder,
  parentSectionId: parent,
  title: key,
  items: <ContentSectionItem>[
    for (final (index, id) in workouts.indexed)
      ContentSectionItem(sortOrder: index + 1, workoutId: id),
  ],
);

String _slugAt(int index) =>
    FreeWorkoutFixtures.listingRows('en')[index]['workout']['slug'] as String;

/// PI2a (PARITY-AUDIT row PI2; RFC-0009 §B.4, §C.3.2, §C.3.4; CNT5d-F07;
/// ONB2-F05): Home's curated sections against 1.8.0 `p001`, `p003`–`p008`,
/// `p072`, `p076`, `p081`–`p086`, `p130` and `p131`.
void main() {
  group('model and resolver', () {
    test('a listing decodes its topics and drops an unknown one', () {
      final row = FreeWorkoutFixtures.listingRows('en').first
        ..['topics'] = <Map<String, dynamic>>[
          <String, dynamic>{'topic': 'fat_burn'},
          <String, dynamic>{'topic': 'keep_fit'},
          <String, dynamic>{'topic': 'yoga_later'},
        ];
      final listing = FreeWorkoutListing.fromJson(row)!;
      expect(listing.topics, <WorkoutTopic>{
        WorkoutTopic.fatBurn,
        WorkoutTopic.keepFit,
      });
      // A 1.7.0 read without the embed has no topics.
      final plain = FreeWorkoutListing.fromJson(
        FreeWorkoutFixtures.listingRows('en').first,
      )!;
      expect(plain.topics, isEmpty);
    });

    test('"quick" means at most 600 s (§C.3.2, CNT5d-F07)', () {
      expect(_listing('a', seconds: 600).isQuick, isTrue);
      expect(_listing('b', seconds: 601).isQuick, isFalse);
      expect(_listing('c', seconds: 0).isQuick, isFalse);
    });

    final catalog = CuratedCatalog(
      workouts: <FreeWorkoutListing>[
        _listing('one', topics: <WorkoutTopic>{WorkoutTopic.keepFit}),
        _listing('two'),
      ],
      programs: const [],
    );

    test('unlisted items are hidden and a duplicate shows once', () {
      final set = SectionSet(<ContentSection>[
        _section(
          'rows',
          SectionLayout.rows,
          workouts: <String>['w-two', 'w-gone', 'w-one', 'w-two'],
        ),
      ]);
      final resolved = resolveCuratedSection(set, 'rows', catalog)!;
      expect(
        <String>[for (final entry in resolved.entries) entry.id],
        <String>['two', 'one'],
      );
    });

    test('a section with only unlisted items, an unknown layout or no '
        'section is hidden', () {
      final set = SectionSet(<ContentSection>[
        _section('gone', SectionLayout.rows, workouts: <String>['w-gone']),
        _section('odd', SectionLayout.unknown, workouts: <String>['w-one']),
      ]);
      expect(resolveCuratedSection(set, 'gone', catalog), isNull);
      expect(resolveCuratedSection(set, 'odd', catalog), isNull);
      expect(resolveCuratedSection(set, 'absent', catalog), isNull);
    });

    test('a tabs parent with no items of its own is kept for its children; '
        'an empty child is dropped (CNT5d-F07)', () {
      final set = SectionSet(<ContentSection>[
        _section('goals', SectionLayout.tabs),
        _section(
          'goals-a',
          SectionLayout.rows,
          parent: 'goals',
          workouts: <String>['w-one'],
        ),
        _section(
          'goals-b',
          SectionLayout.rows,
          parent: 'goals',
          workouts: <String>['w-gone'],
          sortOrder: 2,
        ),
      ]);
      final goals = resolveCuratedSection(set, 'goals', catalog)!;
      expect(goals.entries, isEmpty);
      expect(
        <String>[for (final tab in goals.tabs) tab.key],
        <String>['goals-a'],
      );
      // With no visible child the parent hides.
      final empty = SectionSet(<ContentSection>[
        _section('goals', SectionLayout.tabs),
        _section(
          'goals-b',
          SectionLayout.rows,
          parent: 'goals',
          workouts: <String>['w-gone'],
        ),
      ]);
      expect(resolveCuratedSection(empty, 'goals', catalog), isNull);
    });

    test('topic listings are the fallback of a topic page', () {
      expect(
        <String>[
          for (final entry in catalog.withTopic(WorkoutTopic.keepFit)) entry.id,
        ],
        <String>['one'],
      );
    });

    test('the chips: two rows; levels, topics and equipment targets', () {
      expect(HomeChip.rows.expand((row) => row), hasLength(7));
      expect(HomeChip.beginner.level, ExerciseDifficulty.beginner);
      expect(HomeChip.fatBurn.listQuery, (
        surface: SectionSurface.topic,
        key: 'topic-fat-burn',
        topic: WorkoutTopic.fatBurn,
      ));
      expect(HomeChip.keepFit.listQuery?.key, 'topic-keep-fit');
      expect(HomeChip.withEquipment.listQuery, (
        surface: SectionSurface.discover,
        key: 'discover-with-equipment',
        topic: null,
      ));
      expect(HomeChip.recent.listQuery, isNull);
      expect(HomeChip.advanced.listQuery, isNull);
    });
  });

  group('Home', () {
    late WorkoutHarness h;
    late MemoryLaunchPromoStore promoStore;
    var pumped = false;

    tearDown(() {
      if (pumped) h.dispose();
      pumped = false;
    });

    Future<void> pumpApp(
      WidgetTester tester, {
      Locale locale = AzmLocales.english,
      bool curated = true,
      bool featured = false,
      String? promoShown,
      bool premiumVisible = false,
      void Function(MockBackend backend)? arrange,
    }) async {
      pumped = true;
      promoStore = MemoryLaunchPromoStore(promoShown);
      h = WorkoutHarness(
        overrides: <Override>[
          launchPromoStoreProvider.overrideWithValue(promoStore),
        ],
      );
      tester.view.physicalSize = const Size(360 * 3, 15000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // D-044: the first version is free; a test opts out to see the lock.
      h.backend.freeAccessUntil = premiumVisible ? null : DateTime.utc(2099);
      if (curated) {
        h.backend.homeSections = <Map<String, dynamic>>[
          ...ProgramListingFixtures.homeSectionRows(),
          ...ProgramListingFixtures.curatedHomeSectionRows(),
        ];
        h.backend.topicSections = ProgramListingFixtures.topicSectionRows();
        h.backend.discoverSections = <Map<String, dynamic>>[
          for (final row in ProgramListingFixtures.discoverSectionRows())
            if (featured || row['key'] != 'discover-featured') row,
        ];
      }
      arrange?.call(h.backend);
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The top route's location, including an imperatively pushed one
    /// (`currentConfiguration.uri` keeps the base location for a push).
    String location() {
      final last = h.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .last;
      return last is ImperativeRouteMatch
          ? last.matches.uri.toString()
          : h.container
                .read(routerProvider)
                .routerDelegate
                .currentConfiguration
                .uri
                .toString();
    }

    /// Scrolls a chip row or the goal tabs until [key] is built and shown
    /// (the test font draws wide glyphs, so later items start off-screen).
    Future<void> reveal(WidgetTester tester, String key, String listKey) async {
      final target = find.byKey(Key(key));
      if (tester.any(target.hitTestable())) return;
      final list = find
          .descendant(
            of: find.byKey(Key(listKey)),
            matching: find.byType(Scrollable),
          )
          .first;
      // Back to the start, then forward until the item is shown.
      final rtl = Directionality.of(tester.element(list)) == TextDirection.rtl;
      await tester.drag(list, Offset(rtl ? -3000 : 3000, 0));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(target, 120, scrollable: list);
      await tester.pumpAndSettle();
    }

    Future<void> tapChip(WidgetTester tester, HomeChip chip) async {
      final row = HomeChip.rows.indexWhere((row) => row.contains(chip));
      await reveal(tester, 'home-chip-${chip.name}', 'home-chips-row-$row');
      await tester.tap(find.byKey(Key('home-chip-${chip.name}')));
      await tester.pumpAndSettle();
    }

    double top(WidgetTester tester, String key) =>
        tester.getTopLeft(find.byKey(Key(key))).dy;

    testWidgets('the sections follow the reference order under body focus '
        '(English LTR)', (tester) async {
      await pumpApp(tester);
      final order = <String>[
        'home-levels',
        'home-chips',
        'home-recommended',
        'home-for-you',
        'home-stretch',
        'home-goals',
        'home-explore-more',
      ];
      for (final key in order) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }
      for (var i = 1; i < order.length; i++) {
        expect(
          top(tester, order[i]),
          greaterThan(top(tester, order[i - 1])),
          reason: '${order[i]} below ${order[i - 1]}',
        );
      }
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('We suggest'), findsOneWidget);
      expect(find.text('A more upright stance'), findsOneWidget);
      expect(find.text('3 workouts'), findsOneWidget);
      expect(find.text('Chosen for you'), findsOneWidget);
      expect(find.text('Stretching and warm-ups'), findsOneWidget);
      expect(find.text('Goals many people pick'), findsOneWidget);
      // The unlisted item is hidden: four visible rows.
      expect(_keysStartingWith('home-for-you-row-'), findsNWidgets(4));
      // The keep-fit tab has only an unlisted item: two tabs remain.
      expect(
        find.byKey(const Key('home-goals-tab-home-goals-muscle')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-goals-tab-home-goals-fat-burn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-goals-tab-home-goals-keep-fit')),
        findsNothing,
      );
      // Each goals card lists at most three rows.
      expect(
        _keysStartingWith('home-goals-row-home-goals-muscle-'),
        findsNWidgets(3),
      );
      // No promo without a featured workout.
      expect(find.byKey(const Key('home-promo')), findsNothing);
    });

    testWidgets('Arabic RTL: mirrored rows and localized chips', (
      tester,
    ) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      expect(find.text('الأخيرة'), findsOneWidget);
      expect(find.text('حرق الدهون'), findsOneWidget);
      expect(find.text('مع المعدات'), findsOneWidget);
      expect(find.text('الحفاظ على اللياقة'), findsOneWidget);
      expect(find.text('مقترح لك'), findsOneWidget);
      expect(find.text('اخترناها لك'), findsOneWidget);
      // The first chip starts at the right edge.
      final recent = tester.getRect(find.byKey(const Key('home-chip-recent')));
      final level = tester.getRect(
        find.byKey(const Key('home-chip-intermediate')),
      );
      expect(recent.left, greaterThan(level.left));
      expect(recent.right, closeTo(360 - 16, 1));
      // The image well sits at the start (right) of a row's text.
      final row = find.byKey(Key('home-for-you-row-${_slugAt(3)}'));
      final well = tester.getRect(
        find.descendant(of: row, matching: find.byType(AzmMediaSlot)).first,
      );
      final title = tester.getRect(
        find.descendant(of: row, matching: find.byType(Text)).first,
      );
      expect(well.left, greaterThan(title.right - 1));
    });

    testWidgets('no sections read: Home keeps its built-in order with the '
        'chips', (tester) async {
      await pumpApp(tester, curated: false);
      expect(find.byKey(const Key('home-chips')), findsOneWidget);
      expect(find.byKey(const Key('home-recommended')), findsNothing);
      expect(find.byKey(const Key('home-for-you')), findsNothing);
      expect(find.byKey(const Key('home-stretch')), findsNothing);
      expect(find.byKey(const Key('home-goals')), findsNothing);
      expect(find.byKey(const Key('home-explore-more')), findsOneWidget);
    });

    testWidgets('a failed sections read falls back to the built-in order', (
      tester,
    ) async {
      await pumpApp(
        tester,
        arrange: (backend) => backend.failNextWithKind(
          MockOperation.fetchContentSections,
          AzmErrorKind.network,
        ),
      );
      expect(find.byKey(const Key('home-error')), findsNothing);
      expect(find.byKey(const Key('home-for-you')), findsNothing);
      expect(find.byKey(const Key('home-explore-more')), findsOneWidget);
    });

    testWidgets('"More" opens every visible entry; a row opens the preview', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-for-you-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-for-you-list')), findsOneWidget);
      expect(find.text('Chosen for you'), findsOneWidget);
      expect(_keysStartingWith('curated-row-'), findsNWidgets(4));
      await tester.tap(find.byKey(Key('curated-row-${_slugAt(7)}')));
      await tester.pumpAndSettle();
      expect(
        location(),
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.releaseIdAt(7),
        ),
      );
    });

    testWidgets('Recommended and Stretch open their lists', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-recommended')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-recommended-list')), findsOneWidget);
      expect(_keysStartingWith('curated-row-'), findsNWidgets(3));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-stretch-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-stretch-list')), findsOneWidget);
      expect(_keysStartingWith('curated-row-'), findsNWidgets(3));
    });

    testWidgets('a stretch card opens its workout', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(Key('home-stretch-card-${_slugAt(5)}')));
      await tester.pumpAndSettle();
      expect(
        location(),
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.releaseIdAt(5),
        ),
      );
    });

    testWidgets('Popular goals: a tab turns the page, a swipe selects the tab, '
        '"More" opens the tab\'s list', (tester) async {
      await pumpApp(tester);
      // DR4 (DR1-F01): the tabs are `AzmSelectPill`s.
      AzmSelectPill tab(String key) =>
          tester.widget<AzmSelectPill>(find.byKey(Key('home-goals-tab-$key')));
      expect(tab('home-goals-fat-burn').selected, isFalse);
      expect(tab('home-goals-muscle').selected, isTrue);
      await reveal(
        tester,
        'home-goals-tab-home-goals-fat-burn',
        'home-goals-tabs',
      );
      await tester.tap(
        find.byKey(const Key('home-goals-tab-home-goals-fat-burn')),
      );
      await tester.pumpAndSettle();
      expect(tab('home-goals-fat-burn').selected, isTrue);
      // The last card is shown whole; the previous one peeks (p086).
      final card = tester.getRect(
        find.byKey(const Key('home-goals-card-home-goals-fat-burn')),
      );
      expect(card.left, greaterThan(16));
      expect(card.right, lessThanOrEqualTo(360));
      // Back by a swipe (LTR: drag to the right).
      await tester.drag(
        find.byKey(const Key('home-goals-pager')),
        const Offset(300, 0),
      );
      await tester.pumpAndSettle();
      expect(tab('home-goals-muscle').selected, isTrue);
      await tester.tap(
        find.byKey(const Key('home-goals-more-home-goals-muscle')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-goals-list')), findsOneWidget);
      expect(_keysStartingWith('curated-row-'), findsNWidgets(4));
    });

    testWidgets('chips: Recent opens History, a level opens its list', (
      tester,
    ) async {
      await pumpApp(tester);
      await tapChip(tester, HomeChip.recent);
      expect(location(), '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      h.container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      await tapChip(tester, HomeChip.intermediate);
      expect(find.byType(SearchResultsScreen), findsOneWidget);
      expect(find.text('Intermediate'), findsWidgets);
    });

    testWidgets('chips: the fat-burn topic page lists its programme first '
        '(p076)', (tester) async {
      await pumpApp(tester);
      await tapChip(tester, HomeChip.fatBurn);
      expect(find.byKey(const Key('home-chip-page-fatBurn')), findsOneWidget);
      final rows = _keysStartingWith('curated-row-');
      expect(rows, findsNWidgets(3));
      expect(
        (tester.widget(rows.first).key! as ValueKey<String>).value,
        isNot(startsWith('curated-row-${_slugAt(8)}')),
      );
    });

    testWidgets('chips: keep fit falls back to the topic listings; with '
        'equipment lists Discover\'s collection', (tester) async {
      await pumpApp(
        tester,
        arrange: (backend) =>
            backend.freeWorkoutTopics = <String, List<String>>{
              _slugAt(1): <String>['keep_fit'],
            },
      );
      await tapChip(tester, HomeChip.keepFit);
      expect(_keysStartingWith('curated-row-'), findsOneWidget);
      expect(find.byKey(Key('curated-row-${_slugAt(1)}')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapChip(tester, HomeChip.withEquipment);
      expect(_keysStartingWith('curated-row-'), findsNWidgets(3));
    });

    testWidgets('a list page: empty state, and error with retry', (
      tester,
    ) async {
      await pumpApp(tester, curated: false);
      await tapChip(tester, HomeChip.keepFit);
      expect(find.byKey(const Key('curated-list-empty')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      h.backend.failNextWithKind(
        MockOperation.fetchFreeWorkoutListings,
        AzmErrorKind.network,
      );
      h.container.invalidate(freeWorkoutListingsProvider('en'));
      await tapChip(tester, HomeChip.fatBurn);
      expect(find.byKey(const Key('curated-list-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('curated-list-error')), findsNothing);
    });

    testWidgets('the launch promo offers the featured workout once (p001)', (
      tester,
    ) async {
      await pumpApp(tester, featured: true);
      expect(find.byKey(const Key('home-promo')), findsOneWidget);
      expect(promoStore.workoutId, FreeWorkoutFixtures.workoutIdAt(7));
      await tester.tap(find.byKey(const Key('home-promo-go')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-promo')), findsNothing);
      expect(
        location(),
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.releaseIdAt(7),
        ),
      );
    });

    testWidgets('the promo closes with X (Arabic RTL)', (tester) async {
      await pumpApp(tester, featured: true, locale: AzmLocales.arabic);
      expect(find.text('لنبدأ!'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-promo-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-promo')), findsNothing);
      expect(location(), AzmRoutes.homePath);
    });

    testWidgets('the promo is not shown again for the same workout', (
      tester,
    ) async {
      await pumpApp(
        tester,
        featured: true,
        promoShown: FreeWorkoutFixtures.workoutIdAt(7),
      );
      expect(find.byKey(const Key('home-promo')), findsNothing);
    });

    testWidgets('while Premium surfaces show, a Premium row is hidden as in '
        'search (RP2-D05)', (tester) async {
      await pumpApp(tester, premiumVisible: true);
      await tapChip(tester, HomeChip.fatBurn);
      // The programme only: both workouts on the page are Premium rows.
      expect(_keysStartingWith('curated-row-'), findsOneWidget);
    });
  });

  group('ONB2-F05: Home names onboarding\'s plan through the same read', () {
    const templateRow = ProgramListingRow(
      programId: 'a1000000-0000-4000-8000-0000000000a5',
      familyKey: 'personal-plan',
      level: 'beginner',
      personalLevel: 'beginner',
      personalFocus: 'full_body',
      publishedReleaseId: ProgramListingFixtures.personalPlanReleaseId,
    );

    Future<WorkoutHarness> signedIn(MockBackend backend) async {
      final harness = WorkoutHarness(backend: backend);
      addTearDown(harness.dispose);
      await harness.container.read(sessionControllerProvider.notifier).signIn();
      return harness;
    }

    test('a matching template is "Customised for you"', () async {
      final harness = await signedIn(
        MockBackend(programLevels: true)
          ..programListingRows = <ProgramListingRow>[templateRow],
      );
      final pick = await harness.container.read(homeForYouPickProvider.future);
      expect(pick!.personalised, isTrue);
      expect(
        pick.listing.release.id,
        ProgramListingFixtures.personalPlanReleaseId,
      );
    });

    test('without a template the rows\' challenge is the card, even when '
        'the catalog lists a template', () async {
      final harness = await signedIn(
        MockBackend(programLevels: true)
          ..programListingRows = <ProgramListingRow>[
            const ProgramListingRow(
              programId: ProgramListingFixtures.homeStartProgramId,
              familyKey: 'full-body-challenge',
              level: 'beginner',
              publishedReleaseId: '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d',
            ),
          ],
      );
      final pick = await harness.container.read(homeForYouPickProvider.future);
      expect(pick!.personalised, isFalse);
      expect(pick.listing.programId, ProgramListingFixtures.homeStartProgramId);
    });

    test('a failed row read falls back to CL1b\'s pick', () async {
      final backend = MockBackend(programLevels: true)
        ..failNextWithKind(
          MockOperation.fetchProgramListingRows,
          AzmErrorKind.network,
        );
      final harness = await signedIn(backend);
      final pick = await harness.container.read(homeForYouPickProvider.future);
      expect(pick, isNotNull);
      expect(pick!.personalised, isTrue);
    });
  });
}

Finder _keysStartingWith(String prefix) => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith(prefix),
);
