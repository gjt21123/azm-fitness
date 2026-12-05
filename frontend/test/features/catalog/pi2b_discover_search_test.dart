import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/media/media_disk_cache.dart';
import 'package:azm_app/core/media/media_resolver.dart';
import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/content_section.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/application/discover_sections.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/home/application/home_curation.dart';
import 'package:azm_app/features/search/application/search_filters.dart';
import 'package:azm_app/features/search/presentation/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/content_backed.dart';
import '../../support/fake_media_slot_source.dart';
import '../../support/pi2b_discover_fixtures.dart';
import '../../support/workout_test_harness.dart';

/// PI2b (PARITY-AUDIT PI2's Discover and search half, PI3's client part,
/// PF2-F04): Discover over `content_sections` (1.8.0 `p087`–`p092`), the
/// combined area pages, and the search workout types and quick tile
/// (`p012`, `p014`).
void main() {
  group('combined areas (PI3)', () {
    test('every area belongs to one group, in the reference order', () {
      expect(DiscoverAreaGroup.values, <DiscoverAreaGroup>[
        DiscoverAreaGroup.chest,
        DiscoverAreaGroup.armShoulder,
        DiscoverAreaGroup.gluteLeg,
        DiscoverAreaGroup.abs,
      ]);
      for (final area in DiscoverArea.values) {
        expect(
          DiscoverAreaGroup.values.where((g) => g.areas.contains(area)),
          hasLength(1),
          reason: '$area',
        );
      }
      expect(
        DiscoverAreaGroup.ofWorkoutArea(WorkoutArea.forearm),
        DiscoverAreaGroup.armShoulder,
      );
      expect(
        DiscoverAreaGroup.ofWorkoutArea(WorkoutArea.leg),
        DiscoverAreaGroup.gluteLeg,
      );
      expect(DiscoverAreaGroup.ofWorkoutArea(WorkoutArea.unknown), isNull);
      expect(DiscoverAreaGroup.ofWorkoutArea(null), isNull);
      expect(
        DiscoverAreaGroup.fromQuery('armShoulder'),
        DiscoverAreaGroup.armShoulder,
      );
      // A single area's old value opens its group when the names agree.
      expect(DiscoverAreaGroup.fromQuery('abs'), DiscoverAreaGroup.abs);
      expect(DiscoverAreaGroup.fromQuery('arm'), isNull);
    });

    test('the fallback rows go area by area', () {
      expect(
        DiscoverAreaGroup.armShoulder
            .fallbackRows(pi2bRows)
            .map((row) => row.slug),
        <String>['arm-beginner', 'forearm-beginner', 'shoulder-back-beginner'],
      );
      expect(
        DiscoverAreaGroup.gluteLeg
            .fallbackRows(pi2bRows)
            .map((row) => row.slug),
        <String>['glute-beginner', 'leg-beginner'],
      );
    });

    test('the built-in tiles are the four groups that have a workout', () {
      final sections = DiscoverSections.from(pi2bRows);
      expect(sections.groups.map((g) => g.group), DiscoverAreaGroup.values);
      expect(sections.groups[1].listings, hasLength(3));
    });
  });

  group('search types and the quick tile', () {
    test('types come from the topics, with equipment from the curated '
        'collection, in the reference column order', () {
      final browse = SearchBrowse.from(
        pi2bRows,
        equipmentWorkoutIds: <String>{'w-dumbbell-core'},
      );
      expect(browse.types.map((type) => type.name), <String>[
        'fatBurn',
        'warmUp',
        'muscleBuilding',
        'withEquipment',
        'hiit',
        'stretch',
        'mobility',
      ]);
      expect(browse.focuses, isEmpty);
      final equipment = browse.types.firstWhere((type) => type.isEquipment);
      expect(
        SearchFilter.type(equipment).apply(pi2bRows).map((row) => row.slug),
        <String>['dumbbell-core'],
      );
      expect(
        SearchFilter.type(const SearchType.topic(WorkoutTopic.fatBurn))
            .apply(pi2bRows)
            .map((row) => row.slug),
        <String>['core-finisher-3', 'core-burn-beginner', 'tabata-quick'],
      );
    });

    test('without topics or a collection, the focus types stay', () {
      final browse = SearchBrowse.from(<FreeWorkoutListing>[pi2bRow('plain')]);
      expect(browse.types, isEmpty);
      expect(browse.focuses, <WorkoutFocus>[WorkoutFocus.core]);
    });

    test('"≤ 10 min" is isQuick (≤ 600 s)', () {
      expect(SearchDuration.short.matches(pi2bRow('a', seconds: 600)), isTrue);
      expect(SearchDuration.short.matches(pi2bRow('b', seconds: 601)), isFalse);
      expect(SearchDuration.short.matches(pi2bRow('c', seconds: 0)), isFalse);
      expect(SearchDuration.medium.matches(pi2bRow('b', seconds: 601)), isTrue);
      final browse = SearchBrowse.from(pi2bRows);
      expect(browse.durations.first, SearchDuration.short);
    });
  });

  test('PF2-F04: Restart names the exercise, not the workout', () {
    expect(
      lookupAppL10n(AzmLocales.english).pi2bQuitRestartExercise,
      'Restart this exercise',
    );
    final ar = lookupAppL10n(AzmLocales.arabic).pi2bQuitRestartExercise;
    expect(ar, contains('الحركة'));
    expect(ar, isNot(contains('التمرين')));
  });

  final content = AzmContent.load();

  group('Discover over the curated sections', () {
    late WorkoutHarness h;
    var pumped = false;

    tearDown(() {
      if (pumped) h.dispose();
      pumped = false;
    });

    Future<void> openDiscover(
      WidgetTester tester, {
      Locale locale = AzmLocales.english,
      bool curated = true,
      bool topics = true,
      List<Map<String, dynamic>>? sections,
      List<Override> overrides = const <Override>[],
      double height = 2400,
    }) async {
      pumped = true;
      h = WorkoutHarness(
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => pi2bRows,
          ),
          ...overrides,
        ],
      );
      h.backend.freeAccessUntil = DateTime.utc(2099);
      if (curated) {
        h.backend.discoverSections = sections ?? pi2bDiscoverSections();
      }
      if (topics) h.backend.topicSections = pi2bTopicSections();
      tester.view.physicalSize = Size(1080, height);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
      h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
    }

    /// The top route's location, including a pushed one.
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

    Finder discoverScrollable() => find
        .descendant(
          of: find.byKey(const Key('discover-content')),
          matching: find.byType(Scrollable),
        )
        .first;

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: discoverScrollable(),
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    double offsetOf(WidgetTester tester, Finder finder) =>
        tester.getTopLeft(finder).dy +
        tester.state<ScrollableState>(discoverScrollable()).position.pixels;

    // MEDIA1-F04: only these stable content keys have a binding. A title
    // lookup cannot accidentally pass because the fake answers by exact key.
    const bannerKeys = <String>[
      'discover-stay-active',
      'discover-with-equipment',
    ];
    List<Override> mediaOverrides(FakeMediaSlotSource source) => <Override>[
      mediaSlotSourceProvider.overrideWithValue(source),
      mediaCacheProvider.overrideWithValue(InMemoryMediaCache()),
      mediaDownloaderProvider.overrideWithValue(
        (_) async => Uint8List.fromList(<int>[1]),
      ),
      mediaPictureBuilderProvider.overrideWithValue(
        (_, media, _) => SizedBox(key: Key('resolved-${media.key.id}')),
      ),
    ];
    Finder bannerSlots(String key) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(AzmMediaSlot),
    );

    for (final locale in AzmLocales.supported) {
      final language = locale.languageCode;
      for (final bound in <bool>[true, false]) {
        testWidgets(
          'MEDIA1-F04: stable banner lookup, bound=$bound ($language)',
          (tester) async {
            final source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{
              if (bound)
                for (final key in bannerKeys)
                  key: <MediaSlotFile>[
                    MediaSlotFile(
                      variant: ModelVariant.neutral,
                      role: 'banner',
                      objectPath:
                          'content/section/$key/neutral/banner-v01.webp',
                      kind: MediaKind.image,
                    ),
                  ],
            });
            await openDiscover(
              tester,
              locale: locale,
              overrides: mediaOverrides(source),
            );
            final l10n = lookupAppL10n(locale);
            for (final key in bannerKeys) {
              final section = ContentSection.fromJson(
                pi2bDiscoverSections().singleWhere((row) => row['key'] == key),
                language,
              );
              await reveal(tester, find.byKey(Key(key)));
              final slots = tester.widgetList<AzmMediaSlot>(bannerSlots(key));
              expect(
                slots.where((slot) => slot.mediaKey != null).single.mediaKey,
                AzmMediaKey.section(key, role: AzmMediaRole.banner),
              );
              expect(
                source.reads
                    .where((read) => read.$1 == AzmMediaSubject.section)
                    .expand((read) => read.$2),
                contains(key),
              );
              expect(
                find.byKey(Key('resolved-$key')),
                bound ? findsOneWidget : findsNothing,
              );
              // The decorative figure and localized spoken text survive both
              // a successful lookup and an unbound section.
              expect(slots.where((slot) => slot.figure != null), hasLength(1));
              final count = key == bannerKeys.first ? 2 : 1;
              final spokenTitle = section.subtitle == null
                  ? section.title!
                  : '${section.title}. ${section.subtitle}';
              expect(
                find.bySemanticsLabel(
                  l10n.rp4GroupSemantics(
                    spokenTitle,
                    l10n.rp4CollectionCount(count),
                  ),
                ),
                findsOneWidget,
              );
            }
            final sectionReads = source.reads
                .where((read) => read.$1 == AzmMediaSubject.section)
                .expand((read) => read.$2);
            expect(sectionReads.toSet(), bannerKeys.toSet());
            expect(source.signed, bound ? hasLength(2) : isEmpty);
            expect(tester.takeException(), isNull);
          },
        );
      }

      for (final failedRead in <bool>[false, true]) {
        testWidgets('MEDIA1-F04: built-in collection has no media identity, '
            'failedRead=$failedRead ($language)', (tester) async {
          final source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{});
          await openDiscover(
            tester,
            locale: locale,
            curated: false,
            overrides: <Override>[
              ...mediaOverrides(source),
              if (failedRead)
                curatedSectionsProvider.overrideWith(
                  (ref, surface) async => throw StateError('unavailable'),
                ),
            ],
          );
          await reveal(tester, find.byKey(const Key('free-workouts-entry')));
          final slots = tester.widgetList<AzmMediaSlot>(
            bannerSlots('free-workouts-entry'),
          );
          expect(slots, isNotEmpty);
          expect(slots.every((slot) => slot.mediaKey == null), isTrue);
          expect(slots.where((slot) => slot.figure != null), hasLength(1));
          expect(
            find.text(lookupAppL10n(locale).rp4CollectionTitle),
            findsOneWidget,
          );
          expect(
            source.reads.where((read) => read.$1 == AzmMediaSubject.section),
            isEmpty,
          );
          await tester.tap(find.byKey(const Key('free-workouts-entry')));
          await tester.pumpAndSettle();
          expect(
            location(),
            '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}',
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final locale in AzmLocales.supported) {
      final language = locale.languageCode;
      final stale = language == 'ar'
          ? 'ثلاث حركات في ست دقائق'
          : 'Three moves in six minutes';

      test(
        'DR23-SUB: shared featured fixture matches authored null ($language)',
        () {
          final shared = ContentSection.fromJson(
            pi2bDiscoverSections().first,
            language,
          );
          final authored = ContentSection.fromJson(
            content.sectionRows(SectionSurface.discover).first,
            language,
          );
          expect(authored.subtitle, isNull);
          expect(shared.subtitle, authored.subtitle);
          expect(shared.title, authored.title);
          expect(pi2bDiscoverSections().first['items'], hasLength(1));
        },
      );

      for (final authored in <bool>[false, true]) {
        testWidgets('DR23-SUB: featured route authored=$authored ($language)', (
          tester,
        ) async {
          await openDiscover(
            tester,
            locale: locale,
            sections: authored
                ? content.sectionRows(SectionSurface.discover)
                : null,
            overrides: <Override>[
              freeWorkoutListingsProvider.overrideWith(
                (ref, locale) async =>
                    authored ? content.freeWorkoutListings(locale) : pi2bRows,
              ),
            ],
          );
          final featured = find.byKey(const Key('discover-featured'));
          final title = !authored
              ? 'T core-finisher-3'
              : language == 'ar'
              ? 'خاتمة الجذع: ٣ حركات'
              : 'Core finisher: 3 moves';
          final meta = authored
              ? (language == 'ar'
                    ? '10 دقائق · مبتدئ · 3 حركات'
                    : '10 min · Beginner · 3 exercises')
              : (language == 'ar' ? '9 دقائق · مبتدئ' : '9 min · Beginner');
          expect(
            find.descendant(of: featured, matching: find.text(title)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: featured, matching: find.text(meta)),
            findsOneWidget,
          );
          expect(find.text(stale), findsNothing);
          expect(
            find.bySemanticsLabel(
              lookupAppL10n(locale).rp4FeaturedSemantics(title, meta),
            ),
            findsOneWidget,
          );
          expect(
            Directionality.of(tester.element(featured)),
            language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets(
        'DR23-SUB: deliberate synthetic optional description ($language)',
        (tester) async {
          final description = language == 'ar'
              ? 'وصف اصطناعي للاختبار'
              : 'Synthetic test description';
          final sections = pi2bDiscoverSections();
          for (final translation
              in (sections.first['translations'] as List)
                  .cast<Map<String, dynamic>>()) {
            translation['subtitle'] = description;
          }
          await openDiscover(tester, locale: locale, sections: sections);
          final featured = find.byKey(const Key('discover-featured'));
          expect(
            find.descendant(of: featured, matching: find.text(description)),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel(
              lookupAppL10n(locale).rp4FeaturedSemantics(
                'T core-finisher-3',
                '${lookupAppL10n(locale).freeWorkoutRowMeta(9, language == 'ar' ? 'مبتدئ' : 'Beginner')}. $description',
              ),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('the sections follow the server order and layouts, then '
        "AZM's extras", (tester) async {
      await openDiscover(tester);
      final featured = find.byKey(const Key('discover-featured'));
      expect(
        find.descendant(of: featured, matching: find.text('T core-finisher-3')),
        findsOneWidget,
      );
      // A featured banner has no title of its own.
      expect(find.text('In the spotlight'), findsNothing);
      final order = <Finder>[
        featured,
        find.text('Our picks'),
        find.byKey(const Key('discover-picked-core-burn-beginner')),
        find.byKey(const Key('discover-stay-active')),
        find.text('To get started'),
        find.byKey(const Key('discover-beginners-abs-four-moves')),
        find.text('Short on time'),
        find.byKey(const Key('discover-quick-tabata-quick')),
        find.text('Test yourself'),
        find.byKey(const Key('discover-challenge-plank-ladder')),
        find.text('With equipment'),
        find.byKey(const Key('discover-with-equipment')),
        find.text('Stretching'),
        find.byKey(const Key('discover-stretch-full-body-stretch')),
        find.text('By body area'),
        find.byKey(const Key('discover-group-chest')),
        find.byKey(const Key('free-workouts-entry')),
        find.byKey(const Key('discover-exercise-library')),
      ];
      var previous = double.negativeInfinity;
      for (final finder in order) {
        await reveal(tester, finder);
        expect(finder, findsOneWidget, reason: '$finder');
        final top = offsetOf(tester, finder);
        expect(top, greaterThanOrEqualTo(previous), reason: '$finder');
        previous = top;
      }
      // The built-in sections are gone.
      expect(find.text('Picked for you'), findsNothing);
      expect(find.text('Challenge'), findsNothing);
      // The collection card counts its two listed workouts.
      tester.state<ScrollableState>(discoverScrollable()).position.jumpTo(0);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('discover-stay-active')));
      expect(
        find.descendant(
          of: find.byKey(const Key('discover-stay-active')),
          matching: find.text('2 workouts'),
        ),
        findsOneWidget,
      );
      // An unlisted item is hidden: the equipment banner counts one.
      await reveal(tester, find.byKey(const Key('discover-with-equipment')));
      expect(
        find.bySemanticsLabel(RegExp('With equipment.*1 workout')),
        findsOneWidget,
      );
    });

    testWidgets('the challenge carousel opens a programme; the grid a '
        'workout', (tester) async {
      await openDiscover(tester);
      await reveal(
        tester,
        find.byKey(const Key('discover-challenge-plank-ladder')),
      );
      // The programme's card follows the workout's (keyed by its slug).
      final card = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'discover-challenge-',
            ) &&
            (widget.key! as ValueKey<String>).value !=
                'discover-challenge-plank-ladder',
      );
      expect(card, findsOneWidget);

      final stretch = find.byKey(
        const Key('discover-stretch-morning-mobility'),
      );
      await reveal(tester, stretch);
      await tester.tap(stretch);
      await tester.pumpAndSettle();
      expect(
        location(),
        AzmRoutes.freeWorkoutPreviewLocation('r-morning-mobility'),
      );
    });

    testWidgets('the With equipment banner opens its list', (tester) async {
      await openDiscover(tester);
      final banner = find.byKey(const Key('discover-with-equipment'));
      await reveal(tester, banner);
      expect(
        find.descendant(of: banner, matching: find.text('View all')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: banner, matching: find.text('Dumbbells and bands')),
        findsOneWidget,
      );
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('curated-list')), findsOneWidget);
      expect(find.text('With equipment'), findsOneWidget);
      expect(
        find.byKey(const Key('curated-row-dumbbell-core')),
        findsOneWidget,
      );
    });

    testWidgets('the stay-active card opens its curated list', (tester) async {
      await openDiscover(tester);
      final card = find.byKey(const Key('discover-stay-active'));
      await reveal(tester, card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('curated-list')), findsOneWidget);
      expect(find.byKey(const Key('curated-row-move-more')), findsOneWidget);
      expect(
        find.byKey(const Key('curated-row-morning-mobility')),
        findsOneWidget,
      );
    });

    testWidgets('PI3: the arm & shoulder tile opens the curated area page '
        'in the section order', (tester) async {
      await openDiscover(tester);
      final tile = find.byKey(const Key('discover-group-armShoulder'));
      await reveal(tester, tile);
      expect(find.text('Arm & shoulder'), findsOneWidget);
      expect(find.text('Glutes & legs'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Arm & shoulder. Opens the list'),
        findsOneWidget,
      );
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final header = find.byKey(const Key('free-workouts-area-header'));
      expect(
        find.descendant(of: header, matching: find.text('Arm & shoulder')),
        findsOneWidget,
      );
      final slugs = <String>[
        'arms-no-push-ups',
        'forearm-beginner',
        'arm-beginner',
      ];
      double top(String slug) =>
          tester.getTopLeft(find.byKey(Key('free-workout-$slug'))).dy;
      expect(top(slugs[0]), lessThan(top(slugs[1])));
      expect(top(slugs[1]), lessThan(top(slugs[2])));
      // Only the section's rows: the shoulder workout is not in it.
      expect(
        find.byKey(const Key('free-workout-shoulder-back-beginner')),
        findsNothing,
      );
    });

    testWidgets('PI3: without the topic section the page lists the member '
        'areas (forearm and glutes included)', (tester) async {
      await openDiscover(tester, topics: false);
      final tile = find.byKey(const Key('discover-group-armShoulder'));
      await reveal(tester, tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      for (final slug in <String>[
        'arm-beginner',
        'forearm-beginner',
        'shoulder-back-beginner',
      ]) {
        expect(find.byKey(Key('free-workout-$slug')), findsOneWidget);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      final glutes = find.byKey(const Key('discover-group-gluteLeg'));
      await reveal(tester, glutes);
      await tester.tap(glutes);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('free-workout-glute-beginner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('free-workout-leg-beginner')),
        findsOneWidget,
      );
    });

    testWidgets('an empty read keeps the built-in sections with the '
        'combined tiles', (tester) async {
      await openDiscover(tester, curated: false);
      expect(find.text('Picked for you'), findsOneWidget);
      final tile = find.byKey(const Key('discover-group-gluteLeg'));
      await reveal(tester, tile);
      expect(tile, findsOneWidget);
      expect(
        find.byKey(const Key('discover-group-armShoulder')),
        findsOneWidget,
      );
      expect(find.text('By body area'), findsNothing);
    });

    testWidgets('a failed sections read keeps the built-in sections', (
      tester,
    ) async {
      await openDiscover(
        tester,
        overrides: <Override>[
          curatedSectionsProvider.overrideWith(
            (ref, surface) async => throw StateError('boom'),
          ),
        ],
      );
      expect(find.text('Picked for you'), findsOneWidget);
      expect(find.text('Our picks'), findsNothing);
    });

    testWidgets('while the sections load, Discover shows its skeleton', (
      tester,
    ) async {
      await openDiscover(
        tester,
        overrides: <Override>[
          curatedSectionsProvider.overrideWith(
            (ref, surface) => Future<SectionSet>.delayed(
              const Duration(seconds: 30),
              () => SectionSet.empty,
            ),
          ),
        ],
      );
      expect(find.byKey(const Key('discover-featured')), findsNothing);
      expect(find.text('Picked for you'), findsNothing);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Picked for you'), findsOneWidget);
    });

    testWidgets('Arabic mirrors the tiles and the rows', (tester) async {
      await openDiscover(tester, locale: AzmLocales.arabic);
      expect(find.text('ثلاث حركات في ست دقائق'), findsNothing);
      final banner = find.byKey(const Key('discover-with-equipment'));
      await reveal(tester, banner);
      expect(
        find.descendant(of: banner, matching: find.text('عرض الكل')),
        findsOneWidget,
      );
      final stretch = find.byKey(
        const Key('discover-stretch-full-body-stretch'),
      );
      await reveal(tester, stretch);
      final second = find.byKey(const Key('discover-stretch-morning-mobility'));
      // Column by column: the second item is under the first.
      expect(
        tester.getTopLeft(second).dy,
        greaterThan(tester.getTopLeft(stretch).dy),
      );
      final chest = find.byKey(const Key('discover-group-chest'));
      await reveal(tester, chest);
      final arm = find.byKey(const Key('discover-group-armShoulder'));
      // RTL: the first tile is at the right.
      expect(tester.getCenter(chest).dx, greaterThan(tester.getCenter(arm).dx));
      expect(find.text('الذراع والكتف'), findsOneWidget);
      expect(find.text('الأرداف والساقان'), findsOneWidget);
    });

    testWidgets('200 % text: the curated page lays out without overflow', (
      tester,
    ) async {
      pumped = true;
      h = WorkoutHarness(
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => pi2bRows,
          ),
        ],
      );
      h.backend.discoverSections = pi2bDiscoverSections();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: UncontrolledProviderScope(
            container: h.container,
            child: const AzmApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      for (final key in <String>[
        'discover-with-equipment',
        'discover-stretch-morning-mobility',
        'discover-group-abs',
      ]) {
        await reveal(tester, find.byKey(Key(key)));
        expect(tester.takeException(), isNull, reason: key);
      }
    });
  });

  group('search browse (p012)', () {
    late WorkoutHarness h;

    tearDown(() => h.dispose());

    Future<void> openSearch(WidgetTester tester, {bool curated = true}) async {
      h = WorkoutHarness(
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => pi2bRows,
          ),
        ],
      );
      if (curated) h.backend.discoverSections = pi2bDiscoverSections();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const MaterialApp(
            locale: AzmLocales.english,
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            home: SearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the workout types are the topics and With equipment; a type '
        'opens its list', (tester) async {
      await openSearch(tester);
      for (final name in <String>[
        'fatBurn',
        'warmUp',
        'muscleBuilding',
        'withEquipment',
      ]) {
        expect(find.byKey(Key('search-type-$name')), findsOneWidget);
      }
      // The third column is built once the strip scrolls.
      await tester.drag(
        find.byKey(const Key('search-types')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-type-hiit')), findsOneWidget);
      expect(find.byKey(const Key('search-type-stretch')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('search-types')),
        const Offset(300, 0),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-type-core')), findsNothing);
      await tester.tap(find.byKey(const Key('search-type-withEquipment')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-filter-results')), findsOneWidget);
      expect(
        find.byKey(const Key('search-workout-dumbbell-core')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('search-workout-move-more')), findsNothing);
    });

    testWidgets('without the collection there is no With equipment tile; '
        'the ≤ 10-min tile lists the quick workouts', (tester) async {
      await openSearch(tester, curated: false);
      expect(find.byKey(const Key('search-type-withEquipment')), findsNothing);
      final quick = find.byKey(const Key('search-duration-short'));
      await tester.scrollUntilVisible(
        quick,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('search-browse')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(quick);
      await tester.pumpAndSettle();
      for (final slug in <String>[
        'core-finisher-3',
        'tabata-quick',
        'morning-mobility',
      ]) {
        expect(find.byKey(Key('search-workout-$slug')), findsOneWidget);
      }
      expect(find.byKey(const Key('search-workout-move-more')), findsNothing);
    });
  });
}
