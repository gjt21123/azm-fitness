import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/ui/azm_day_chip.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/discover_test_helpers.dart';
import '../../../support/workout_test_harness.dart';

FreeWorkoutListing _area(
  String slug,
  WorkoutFocus focus,
  ExerciseDifficulty level,
  String title, {
  int sortOrder = 1,
}) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: focus,
  difficulty: level,
  sortOrder: sortOrder,
  slug: slug,
  area: testAreaOfSlug(slug),
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: 600,
  title: title,
);

/// CNT1's level × area rows as the listing returns them after CNT2; no arm
/// or shoulder & back rows, so those tabs must not show.
final List<FreeWorkoutListing> _areaRows = <FreeWorkoutListing>[
  _area(
    'abs-advanced',
    WorkoutFocus.core,
    ExerciseDifficulty.advanced,
    'Abs advanced',
  ),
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

/// RP2b (D-048): Home's 1.8.0 deltas (`ANALYSIS-1.8.0.md` §4 RP2): the
/// streak flame and screen (`p011`), search with its four filters and the
/// no-results state (`p012`–`p015`), the full-screen weekly-goal editor
/// with the first-day sheet (`p009`/`p010`), body focus by area (`p065`),
/// and the challenge carousel's "More" and card behaviour (`p016`).
void main() {
  late WorkoutHarness h;
  late InMemoryDeviceProfileStore deviceStore;

  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    List<Override> overrides = const <Override>[],
    bool enroll = false,
    void Function(MockBackend backend)? arrange,
  }) async {
    deviceStore = InMemoryDeviceProfileStore();
    h = WorkoutHarness(deviceProfileStore: deviceStore, overrides: overrides);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    if (enroll) await h.enroll();
    arrange?.call(h.backend);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  Future<void> completeDayOne() async {
    final started = await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-000000000041',
      enrollmentId: (await h.enroll()).enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: h.clock.now(),
    );
    h.clock.advance(const Duration(minutes: 5));
    await h.backend.completeWorkout(
      clientSessionId: started.clientSessionId,
      finishedAt: h.clock.now(),
      activeDurationSeconds: 240,
    );
  }

  group('streak', () {
    testWidgets('the flame opens the streak screen; Start opens the free '
        'workouts without a programme', (tester) async {
      await pumpApp(tester);
      final flame = find.byKey(const Key('home-streak'));
      expect(flame, findsOneWidget);
      // At 0 the flame carries no number (p002).
      expect(find.byKey(const Key('home-streak-count')), findsNothing);
      expect(find.byTooltip('Streak: 0 days'), findsOneWidget);

      await tester.tap(flame);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
      expect(find.text('Day streak'), findsOneWidget);
      expect(find.text('Best: 0 days'), findsOneWidget);
      expect(
        find.text(
          'Ready to get back on track? Today is your new chance to beat '
          'yourself!',
        ),
        findsOneWidget,
      );
      // The week of today (Wednesday 2 September 2026), Sunday first: no
      // day was chosen, and English's own first day is Sunday (PF4,
      // PAR1-Q12).
      expect(
        find.byKey(const Key('home-streak-day-2026-08-30')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-streak-day-2026-09-05')),
        findsOneWidget,
      );
      // PF4 (p011): three-letter names over grey-filled circles.
      for (final name in <String>['Sun', 'Wed', 'Sat']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(
        tester
            .widget<AzmPlanDayChip>(
              find.byKey(const Key('home-streak-day-2026-09-01')),
            )
            .state,
        AzmPlanDayState.locked,
      );
      expect(find.byKey(const Key('home-streak-laurel-start')), findsOneWidget);
      expect(find.byKey(const Key('home-streak-laurel-end')), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-streak-start')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-streak-screen')), findsNothing);
      expect(location(), contains(AzmRoutes.freeWorkoutsPath));
    });

    testWidgets('Arabic: a day done today shows the count, the check and '
        '"come back tomorrow"', (tester) async {
      deviceStore = InMemoryDeviceProfileStore();
      h = WorkoutHarness(deviceProfileStore: deviceStore);
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await completeDayOne();
      h.container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.arabic);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();

      final count = find.byKey(const Key('home-streak-count'));
      expect(tester.widget<Text>(count).data, '1');
      // The flame sits at the end: the left edge in RTL.
      expect(
        tester.getCenter(find.byKey(const Key('home-streak'))).dx,
        lessThan(tester.getCenter(find.text('التمارين المنزلية')).dx),
      );
      await tester.tap(find.byKey(const Key('home-streak')));
      await tester.pumpAndSettle();
      expect(find.text('من الأيام المتتالية'), findsOneWidget);
      expect(find.text('الأفضل: يوم واحد'), findsOneWidget);
      expect(
        find.text('تمرّنت اليوم. عد غدًا لتحافظ على سلسلتك!'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<AzmPlanDayChip>(
              find.byKey(const Key('home-streak-day-2026-09-02')),
            )
            .state,
        AzmPlanDayState.done,
      );
      // PF4: AZM's three-letter Arabic names (Sunday first, PAR1-Q12).
      for (final name in <String>['أحد', 'أرب', 'سبت']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      await tester.tap(find.byKey(const Key('home-streak-start')));
      await tester.pumpAndSettle();
      // Enrolled: "Start workout" opens the day "Go" would.
      expect(location(), startsWith(AzmRoutes.workoutPath));
    });
  });

  group('search', () {
    testWidgets('the field opens browse; a filter lists its workouts; a row '
        'opens the preview', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-search')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-screen')), findsOneWidget);
      expect(find.text('Workout type'), findsOneWidget);
      expect(find.text('Level'), findsOneWidget);
      expect(find.text('Duration'), findsOneWidget);
      // The mock listing has no CNT1 areas: DR4 (PI2b-F04) shows only the
      // Full body well, from the listings' full-body focus; no workout
      // under 11 minutes: no "Up to 10 min" tile.
      expect(find.text('Body focus'), findsOneWidget);
      expect(find.byKey(const Key('search-area-fullBody')), findsOneWidget);
      expect(find.byKey(const Key('search-area-abs')), findsNothing);
      expect(find.byKey(const Key('search-duration-short')), findsNothing);

      await tester.tap(find.byKey(const Key('search-level-beginner')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-filter-results')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Beginner'), findsOneWidget);
      expect(
        find.byKey(const Key('search-workout-full-body-a')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('search-workout-upper-body-bodyweight')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('search-workout-full-body-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
      expect(find.text('Full body A'), findsWidgets);
    });

    testWidgets('typing finds plans and workouts; nothing found shows the '
        'no-results state; Cancel closes', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-search')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search-field')), 'home');
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const Key('search-program-${MockBackend.knownProgramReleaseId}'),
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('search-field')), 'plank');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-no-results')), findsOneWidget);
      expect(find.text('Sorry, no results found.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('search-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-browse')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('search-field')), 'home');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const Key('search-program-${MockBackend.knownProgramReleaseId}'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-screen')), findsNothing);
      expect(
        location(),
        programDetailLocation(MockBackend.knownProgramReleaseId),
      );
    });

    testWidgets('Arabic: the query ignores diacritics and alef forms', (
      tester,
    ) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      await tester.tap(find.byKey(const Key('home-search')));
      await tester.pumpAndSettle();
      expect(find.text('ابحث في التمارين والخطط…'), findsOneWidget);
      // «الجسم كاملاً أ» typed without the tanween and with a bare alef.
      await tester.enterText(
        find.byKey(const Key('search-field')),
        'الجسم كاملا ا',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search-workout-full-body-a')),
        findsOneWidget,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('search-field'))),
        ),
        TextDirection.rtl,
      );
      await tester.tap(find.byKey(const Key('search-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home')), findsOneWidget);
    });

    testWidgets('an offline listing shows the error with retry', (
      tester,
    ) async {
      await pumpApp(
        tester,
        arrange: (backend) => backend.failNextWithKind(
          MockOperation.fetchFreeWorkoutListings,
          AzmErrorKind.network,
        ),
      );
      await tester.tap(find.byKey(const Key('home-search')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-browse')), findsOneWidget);
    });
  });

  group('weekly-goal editor', () {
    testWidgets('the grid and the first-day sheet save the goal and move '
        'the week', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-weekly-goal-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Set your weekly goal'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('home-goal-days-3'))),
        isSemantics(isSelected: true, label: '3 days'),
      );
      await tester.tap(find.byKey(const Key('home-goal-days-5')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home-goal-first-day')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home-goal-first-day-sheet')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('home-goal-first-day-6')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-goal-first-day-save')));
      await tester.pumpAndSettle();
      expect(find.text('Saturday'), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-goal-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-goal-editor')), findsNothing);
      expect(
        h.container
            .read(sessionControllerProvider)
            .profile
            ?.trainingDaysPerWeek,
        5,
      );
      // BEP1c (RFC-0007 §C.2): the account holds the first day, which
      // moves the server's weekly-goal week; nothing stays on the phone.
      final profile = h.container.read(sessionControllerProvider).profile!;
      expect(profile.weekStartsOn, DateTime.saturday);
      expect(
        (await h.backend.fetchMetricsWeeklyGoal())!.weekStart,
        '2026-08-29',
      );
      expect(deviceStore.entries[profile.userId]?.firstDayOfWeek, isNull);
      // Home's week now starts on Saturday 29 August.
      expect(
        find.byKey(const Key('home-weekly-goal-day-2026-08-29')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-weekly-goal-day-2026-08-31')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-weekly-goal-day-2026-09-05')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('home-weekly-goal')),
          matching: find.text('/5'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('home-weekly-goal')),
          matching: find.text('0/5'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Cancel on the first-day sheet keeps the day; an offline save '
        'keeps the editor with the reason', (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      await tester.tap(find.byKey(const Key('home-weekly-goal-edit')));
      await tester.pumpAndSettle();
      expect(find.text('حدد هدفك الأسبوعي'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-goal-first-day')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-goal-first-day-6')));
      await tester.tap(find.byKey(const Key('home-goal-first-day-cancel')));
      await tester.pumpAndSettle();
      // No day chosen yet: the Arabic default, Sunday (PF4, PAR1-Q12).
      expect(find.text('الأحد'), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-goal-days-4')));
      await tester.pumpAndSettle();
      h.backend.failNextWithKind(
        MockOperation.upsertProfilePreferences,
        AzmErrorKind.network,
      );
      await tester.tap(find.byKey(const Key('home-goal-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-goal-editor')), findsOneWidget);
      expect(find.byKey(const Key('home-goal-error')), findsOneWidget);
      expect(
        find.text('تعذّر حفظ هدفك. تحقّق من اتصالك وحاول مجددًا.'),
        findsOneWidget,
      );
      expect(
        h.container
            .read(sessionControllerProvider)
            .profile
            ?.trainingDaysPerWeek,
        3,
      );
      await tester.tap(find.byKey(const Key('home-goal-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-goal-editor')), findsNothing);
      expect(
        h.container
            .read(sessionControllerProvider)
            .profile
            ?.trainingDaysPerWeek,
        4,
      );
    });
  });

  group('body focus', () {
    testWidgets('area tabs only for areas with content; rows by level with '
        'the bolts and "Last time"', (tester) async {
      await pumpApp(
        tester,
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => _areaRows,
          ),
          sessionHistoryProvider.overrideWith(
            (ref) async => <WorkoutSessionSummary>[
              WorkoutSessionSummary(
                id: 's-1',
                clientSessionId: 'c-1',
                planDayId: null,
                status: WorkoutSessionStatus.completed,
                startedAt: DateTime.utc(2026, 8, 30, 8),
                finishedAt: DateTime.utc(2026, 8, 30, 8, 20),
                finishedLocalDate: '2026-08-30',
                workoutRelease: const SessionWorkoutRelease(
                  id: 'r-abs-beginner',
                  titles: <String, String>{'en': 'Abs beginner'},
                ),
              ),
            ],
          ),
        ],
      );
      final section = find.byKey(const Key('home-levels'));
      await reveal(tester, section);
      expect(find.text('Body focus'), findsOneWidget);
      expect(find.byKey(const Key('home-area-abs-tab')), findsOneWidget);
      expect(find.byKey(const Key('home-area-chest-tab')), findsOneWidget);
      expect(find.byKey(const Key('home-area-leg-tab')), findsOneWidget);
      expect(find.byKey(const Key('home-area-arm-tab')), findsNothing);
      expect(find.byKey(const Key('home-area-shoulderBack-tab')), findsNothing);
      expect(
        tester.getSemantics(find.byKey(const Key('home-area-abs-tab'))),
        isSemantics(isSelected: true),
      );

      final beginner = find.byKey(const Key('home-level-workout-abs-beginner'));
      final intermediate = find.byKey(
        const Key('home-level-workout-abs-intermediate'),
      );
      final advanced = find.byKey(const Key('home-level-workout-abs-advanced'));
      await reveal(tester, advanced);
      // Beginner, intermediate, advanced, whatever the listing's order.
      expect(
        tester.getCenter(beginner).dy,
        lessThan(tester.getCenter(intermediate).dy),
      );
      expect(
        tester.getCenter(intermediate).dy,
        lessThan(tester.getCenter(advanced).dy),
      );
      expect(
        find.byKey(const Key('home-level-last-abs-beginner')),
        findsOneWidget,
      );
      expect(find.text('Last time: Aug 30'), findsOneWidget);
      expect(
        find.byKey(const Key('home-level-last-abs-intermediate')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('home-level-workout-chest-beginner')),
        findsNothing,
      );

      // PF4 (p065): the reference's tab order, abs before chest before leg.
      expect(
        tester.getCenter(find.byKey(const Key('home-area-abs-tab'))).dx,
        lessThan(
          tester.getCenter(find.byKey(const Key('home-area-chest-tab'))).dx,
        ),
      );
      await tester.ensureVisible(find.byKey(const Key('home-area-chest-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home-area-chest-tab')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home-level-workout-chest-beginner')),
        findsOneWidget,
      );
      expect(beginner, findsNothing);
    });
  });

  group('challenges', () {
    testWidgets('"More" opens the list with level tabs', (tester) async {
      await pumpApp(tester);
      await reveal(tester, find.byKey(const Key('home-challenges-more')));
      await tester.tap(find.byKey(const Key('home-challenges-more')));
      await tester.pumpAndSettle();
      expect(
        h.container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .last
            .matchedLocation,
        AzmRoutes.homeChallengesLocation,
      );
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      // DR4: one name for the section, as on Home.
      expect(find.widgetWithText(AppBar, 'Challenge'), findsOneWidget);
      expect(find.byKey(const Key('program-filter-all')), findsOneWidget);
      final cards = find.byKey(
        const Key('program-card-${MockBackend.knownProgramReleaseId}'),
      );
      expect(cards, findsOneWidget);
    });

    testWidgets('enrolled: the card body opens today\'s day, the arrow the '
        'map', (tester) async {
      await pumpApp(tester, enroll: true);
      const id = MockBackend.knownProgramReleaseId;
      await reveal(tester, find.byKey(const Key('home-challenges')));
      expect(
        find.descendant(
          of: find.byKey(const Key('home-challenge-cta-$id')),
          // PF4 (p129): English capitals on the card.
          matching: find.text('START DAY 1'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('home-challenge-$id')));
      await tester.pumpAndSettle();
      expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');

      h.container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('home-challenges')));
      await tester.tap(find.byKey(const Key('home-challenge-map-$id')));
      await tester.pumpAndSettle();
      expect(location(), programScheduleLocation(id));
    });
  });
}
