import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/ui/azm_tab_page_header.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/discover_test_helpers.dart';
import '../../../support/workout_test_harness.dart';

FreeWorkoutListing _area(
  String slug,
  WorkoutFocus focus,
  ExerciseDifficulty level,
  String title,
) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: focus,
  difficulty: level,
  sortOrder: 1,
  slug: slug,
  area: testAreaOfSlug(slug),
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: 600,
  title: title,
);

/// CNT1's level × area rows, as the listing returns them after CNT2.
final List<FreeWorkoutListing> _areaRows = <FreeWorkoutListing>[
  _area(
    'abs-beginner',
    WorkoutFocus.core,
    ExerciseDifficulty.beginner,
    'Abs beginner',
  ),
  _area(
    'abs-intermediate',
    WorkoutFocus.core,
    ExerciseDifficulty.intermediate,
    'Abs intermediate',
  ),
  _area(
    'chest-beginner',
    WorkoutFocus.upperBody,
    ExerciseDifficulty.beginner,
    'Chest beginner',
  ),
  _area(
    'leg-beginner',
    WorkoutFocus.lowerBody,
    ExerciseDifficulty.beginner,
    'Leg beginner',
  ),
];

/// RP4 (D-043, d067/d068, F20) and RP4b (D-048, 1.8.0 p087–p092): the
/// Discover tab, its search, history, challenge and area pages.
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> openDiscover(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    List<Override> overrides = const <Override>[],
    MockBackend? backend,
  }) async {
    h = WorkoutHarness(backend: backend, overrides: overrides);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
  }

  testWidgets('the sections follow the reference order', (tester) async {
    await openDiscover(tester);

    expect(find.text('DISCOVER'), findsOneWidget);
    // p087: search, then the history clock.
    final search = tester.getCenter(find.byKey(const Key('discover-search')));
    final history = tester.getCenter(find.byKey(const Key('discover-recent')));
    expect(search.dx, lessThan(history.dx));
    // The banner leads with the first beginner workout.
    final featured = find.byKey(const Key('discover-featured'));
    expect(
      find.descendant(of: featured, matching: find.text('Full body A')),
      findsOneWidget,
    );
    // PF4 (p087, p088): the reference's section names.
    expect(find.text('Picked for you'), findsOneWidget);
    final sections = <Finder>[
      featured,
      find.text('Picked for you'),
      find.byKey(const Key('free-workouts-entry')),
      find.text('For beginners'),
      find.text('Quick workout'),
      find.text('Challenge'),
      find.text('Body focus'),
      find.byKey(const Key('discover-exercise-library')),
    ];
    var previousTop = double.negativeInfinity;
    for (final section in sections) {
      await scrollDiscoverTo(tester, section);
      final top = tester.getTopLeft(section).dy;
      final scrolled = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const Key('discover-content')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels;
      expect(top + scrolled, greaterThan(previousTop), reason: '$section');
      previousTop = top + scrolled;
    }
    // The mock carries no CNT1 area slugs: the focus values stand in.
    expect(find.byKey(const Key('discover-group-full_body')), findsOneWidget);
  });

  testWidgets('a card opens the workout preview', (tester) async {
    await openDiscover(tester);
    await tester.tap(find.byKey(const Key('discover-featured')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.text('Full body A'), findsWidgets);
  });

  testWidgets('a body-focus tile opens the list on that focus', (tester) async {
    await openDiscover(tester);
    final tile = find.byKey(const Key('discover-group-core'));
    await scrollDiscoverTo(tester, tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
    final chip = tester.widget<ChoiceChip>(
      find.byKey(const Key('free-workout-focus-core')),
    );
    expect(chip.selected, isTrue);
  });

  testWidgets('CNT1 areas: Body focus shows the areas and a tile lists only '
      'its workouts, without focus chips', (tester) async {
    await openDiscover(
      tester,
      overrides: <Override>[
        freeWorkoutListingsProvider.overrideWith(
          (ref, locale) async => _areaRows,
        ),
      ],
    );
    final abs = find.byKey(const Key('discover-group-abs'));
    await scrollDiscoverTo(tester, abs);
    expect(find.text('Abs'), findsOneWidget);
    expect(find.text('Chest'), findsOneWidget);
    // PI3 (p091): the leg workouts are under the combined "Glutes & legs".
    expect(find.text('Glutes & legs'), findsOneWidget);
    expect(find.byKey(const Key('discover-group-arm')), findsNothing);

    await tester.tap(abs);
    await tester.pumpAndSettle();
    // RP4b (p092): the area page, a dark header with the name and the
    // introduction, then every level's rows without chips.
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
    final header = find.byKey(const Key('free-workouts-area-header'));
    expect(
      find.descendant(of: header, matching: find.text('Abs')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: header,
        matching: find.textContaining('focused abs workouts'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('free-workout-focus-core')), findsNothing);
    expect(find.byKey(const Key('free-workout-level-all')), findsNothing);
    expect(find.byKey(const Key('free-workout-abs-beginner')), findsOneWidget);
    expect(
      find.byKey(const Key('free-workout-abs-intermediate')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('free-workout-chest-beginner')), findsNothing);
  });

  testWidgets('the history clock opens the history and Done comes back', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 10, 21, 9);
    final backend = MockBackend(clock: () => now);
    await backend.startFreeWorkout(
      clientSessionId: 'rp4-recent',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: now.subtract(const Duration(minutes: 30)),
    );
    await backend.completeWorkout(
      clientSessionId: 'rp4-recent',
      finishedAt: now.subtract(const Duration(minutes: 10)),
      activeDurationSeconds: 900,
    );
    await openDiscover(tester, backend: backend);

    await tester.tap(find.byKey(const Key('discover-recent')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-calendar')), findsOneWidget);
    expect(find.text('Full body A'), findsWidgets);
    // DR3 (p072): reached by the clock, History has its back arrow only.
    expect(find.byKey(const Key('history-done')), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discover-content')), findsOneWidget);
  });

  testWidgets('search matches titles and says when nothing matches', (
    tester,
  ) async {
    await openDiscover(tester);
    await tester.tap(find.byKey(const Key('discover-search')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('discover-search-field'));
    expect(field, findsOneWidget);

    await tester.enterText(field, 'full body a');
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('discover-search-full-body-a'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('discover-search-results')),
        matching: find.text('Full body A'),
      ),
      findsOneWidget,
    );

    await tester.enterText(field, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('discover-search-empty')), findsOneWidget);
    expect(find.text('Sorry, no results found.'), findsOneWidget);

    await tester.enterText(field, 'full body a');
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
  });

  testWidgets('a challenge card opens its programme', (tester) async {
    await openDiscover(tester);
    final strip = find.byKey(const Key('discover-challenges'));
    await scrollDiscoverTo(tester, strip);
    final card = find
        .descendant(
          of: strip,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'discover-challenge-',
                ),
          ),
        )
        .first;
    final id = (tester.widget(card).key! as ValueKey<String>).value.substring(
      'discover-challenge-'.length,
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
    final detail = find.byType(ProgramDetailScreen);
    expect(detail, findsOneWidget);
    expect(tester.widget<ProgramDetailScreen>(detail).programReleaseId, id);
  });

  testWidgets('the exercise library entry opens the catalog search', (
    tester,
  ) async {
    await openDiscover(tester);
    final entry = find.byKey(const Key('discover-exercise-library'));
    await scrollDiscoverTo(tester, entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('catalog-search')), findsOneWidget);
    expect(find.text('Exercise library'), findsOneWidget);
  });

  testWidgets('a failed read shows the error with retry, the library stays', (
    tester,
  ) async {
    final backend = MockBackend();
    backend.failNextWithKind(
      MockOperation.fetchFreeWorkoutListings,
      AzmErrorKind.network,
    );
    await openDiscover(tester, backend: backend);
    expect(find.byKey(const Key('free-workouts-offline')), findsOneWidget);
    expect(find.byKey(const Key('discover-exercise-library')), findsOneWidget);
  });

  testWidgets('Arabic RTL: the title is at the right and localized', (
    tester,
  ) async {
    await openDiscover(tester, locale: AzmLocales.arabic);
    // The bottom bar's tab carries the same word.
    final title = find.descendant(
      of: find.byType(AzmTabPageHeader),
      matching: find.text('اكتشف'),
    );
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(tester.getRect(title).right, greaterThan(300));
    expect(find.text('اخترنا لك'), findsOneWidget);
  });
}
