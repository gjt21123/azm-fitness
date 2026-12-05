import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// CL1b (RFC-0009 §I; 1.8.0 `p016`, `p141`, `p065`, `p002`): the challenge
/// list from `program_listings` with its goal tabs and the "Customised for
/// you" card, the level selector in its four states (single level, switch
/// with nothing done, switch with progress, offline), the Home carousel in
/// a section's order with its fallback, and the seven body-focus tabs, in
/// English LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  WorkoutHarness harness({
    bool levels = true,
    List<Override> overrides = const <Override>[],
  }) {
    final clock = ManualWorkoutClock();
    return WorkoutHarness(
      clock: clock,
      backend: MockBackend(programLevels: levels, clock: () => clock.now()),
      overrides: overrides,
    );
  }

  Future<void> pumpAt(
    WidgetTester tester,
    String path, {
    Locale locale = AzmLocales.english,
    Size size = const Size(1080, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(path);
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> chooseLevel(WidgetTester tester, String level) async {
    await tester.tap(find.byKey(const Key('program-level-entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-level-sheet')), findsOneWidget);
    await tester.tap(find.byKey(Key('program-level-option-$level')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('program-level-done')));
    await tester.pumpAndSettle();
  }

  Future<String?> activeReleaseId() async =>
      (await h.backend.fetchActiveEnrollment(locale: 'en'))?.release.id;

  group('challenge list (p016)', () {
    testWidgets('goal tabs over the families; one card per family', (
      tester,
    ) async {
      h = harness(levels: false);
      await pumpAt(tester, AzmRoutes.programsPath);
      // Home Start is full body; Strength Plus builds muscle; nothing in
      // the mock is a weight-loss family, so that tab is not offered.
      expect(find.byKey(const Key('program-filter-all')), findsOneWidget);
      expect(
        find.byKey(const Key('program-filter-muscleBuilding')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('program-filter-fullBody')), findsOneWidget);
      expect(find.byKey(const Key('program-filter-weightLoss')), findsNothing);
      expect(
        find.byKey(Key('program-row-${MockBackend.knownProgramReleaseId}')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('program-filter-muscleBuilding')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('program-row-${MockBackend.gatedProgramReleaseId}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('program-row-${MockBackend.knownProgramReleaseId}')),
        findsNothing,
      );
      expect(find.text('Muscle building'), findsOneWidget);
    });

    testWidgets('the template first as "Customised for you"; a family with '
        'levels is one card', (tester) async {
      h = harness();
      await pumpAt(tester, AzmRoutes.programsPath, locale: AzmLocales.arabic);
      expect(
        find.byKey(
          Key(
            'program-for-you-${ProgramListingFixtures.personalPlanReleaseId}',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('مخصصة لك'), findsOneWidget);
      expect(
        find.byKey(
          Key(
            'program-row-${ProgramListingFixtures.homeStartIntermediateReleaseId}',
          ),
        ),
        findsNothing,
      );
      expect(find.text('الجسم كاملاً'), findsOneWidget);
    });

    testWidgets('an error offers retry; retry reads the catalog again', (
      tester,
    ) async {
      h = harness(levels: false);
      h.backend.failNextWithKind(
        MockOperation.fetchPublishedProgramReleases,
        AzmErrorKind.network,
      );
      await pumpAt(tester, AzmRoutes.programsPath);
      expect(find.text('Try again'), findsWidgets);
      await tester.tap(find.text('Try again').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('program-row-${MockBackend.knownProgramReleaseId}')),
        findsOneWidget,
      );
    });
  });

  group('level selector (p141, RFC-0009 §C.3.3)', () {
    testWidgets('single level: a plain label, no pencil', (tester) async {
      h = harness();
      await pumpAt(
        tester,
        programDetailLocation(MockBackend.gatedProgramReleaseId),
      );
      expect(find.byKey(const Key('program-level-label')), findsOneWidget);
      expect(find.text('Intermediate'), findsOneWidget);
      expect(find.byKey(const Key('program-level-entry')), findsNothing);
    });

    testWidgets('before enrolment a level opens the sibling\'s map', (
      tester,
    ) async {
      h = harness();
      await pumpAt(
        tester,
        programDetailLocation(MockBackend.knownProgramReleaseId),
        locale: AzmLocales.arabic,
      );
      expect(find.byKey(const Key('program-level-current')), findsOneWidget);
      await chooseLevel(tester, 'advanced');
      expect(
        location(),
        programDetailLocation(
          ProgramListingFixtures.homeStartAdvancedReleaseId,
        ),
      );
      expect(find.text('بداية من المنزل — متقدم'), findsOneWidget);
      expect(await activeReleaseId(), isNull);
    });

    testWidgets('switch with nothing done: at once, no sheet', (tester) async {
      h = harness();
      await h.enroll();
      await pumpAt(
        tester,
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      await chooseLevel(tester, 'intermediate');
      expect(find.byKey(const Key('level-switch-sheet')), findsNothing);
      expect(
        await activeReleaseId(),
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
      expect(
        location(),
        programScheduleLocation(
          ProgramListingFixtures.homeStartIntermediateReleaseId,
        ),
      );
      expect(find.byKey(const Key('level-switch-done')), findsOneWidget);
      expect(find.text('Home Start — intermediate'), findsOneWidget);
    });

    testWidgets('switch with progress: the day-1 sheet first; Cancel keeps '
        'the plan', (tester) async {
      h = harness();
      final enrollment = await h.enroll();
      final started = await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-000000000071',
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        startedAt: h.clock.now(),
      );
      h.clock.advance(const Duration(minutes: 5));
      await h.backend.completeWorkout(
        clientSessionId: started.clientSessionId,
        finishedAt: h.clock.now(),
        activeDurationSeconds: 240,
      );
      await pumpAt(
        tester,
        programScheduleLocation(MockBackend.knownProgramReleaseId),
        locale: AzmLocales.arabic,
      );
      await chooseLevel(tester, 'intermediate');
      expect(find.byKey(const Key('level-switch-sheet')), findsOneWidget);
      expect(find.textContaining('اليوم الأول'), findsOneWidget);
      await tester.tap(find.byKey(const Key('level-switch-cancel')));
      await tester.pumpAndSettle();
      expect(await activeReleaseId(), MockBackend.knownProgramReleaseId);

      await chooseLevel(tester, 'intermediate');
      await tester.tap(find.byKey(const Key('level-switch-confirm')));
      await tester.pumpAndSettle();
      expect(
        await activeReleaseId(),
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
    });

    testWidgets('offline: nothing changes and it says so', (tester) async {
      h = harness();
      await h.enroll();
      await pumpAt(
        tester,
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      h.backend.failNextWithKind(
        MockOperation.leaveProgram,
        AzmErrorKind.network,
      );
      await chooseLevel(tester, 'intermediate');
      expect(find.byKey(const Key('level-switch-error')), findsOneWidget);
      expect(
        find.text("You're offline. Your level was not changed."),
        findsOneWidget,
      );
      expect(await activeReleaseId(), MockBackend.knownProgramReleaseId);
      expect(
        location(),
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
    });

    testWidgets('the new level fails after the leave: Retry starts it', (
      tester,
    ) async {
      h = harness();
      await h.enroll();
      await pumpAt(
        tester,
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      h.backend.failNextWithKind(
        MockOperation.enrollInProgram,
        AzmErrorKind.network,
      );
      await chooseLevel(tester, 'advanced');
      expect(find.byKey(const Key('level-switch-failed')), findsOneWidget);
      await tester.tap(find.byKey(const Key('level-switch-retry')));
      await tester.pumpAndSettle();
      expect(
        await activeReleaseId(),
        ProgramListingFixtures.homeStartAdvancedReleaseId,
      );
    });

    testWidgets('a sibling\'s map while following another level offers the '
        'switch', (tester) async {
      h = harness();
      await h.enroll();
      await pumpAt(
        tester,
        programDetailLocation(
          ProgramListingFixtures.homeStartIntermediateReleaseId,
        ),
      );
      expect(find.byKey(const Key('program-enroll')), findsNothing);
      await tester.tap(find.byKey(const Key('program-switch-level')));
      await tester.pumpAndSettle();
      expect(
        await activeReleaseId(),
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
    });

    testWidgets('the relative adjustment moved to the ⋮ menu', (tester) async {
      h = harness();
      await h.enroll();
      await pumpAt(
        tester,
        programScheduleLocation(MockBackend.knownProgramReleaseId),
      );
      expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
      await tester.tap(find.byKey(const Key('schedule-plan-controls')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('adjust-plan-entry')), findsOneWidget);
      expect(
        find.text('Adjust plan difficulty\nCurrent: As designed'),
        findsOneWidget,
      );
    });
  });

  group('Home (p002, p065)', () {
    FreeWorkoutListing row(String slug, WorkoutArea area, int order) =>
        FreeWorkoutListing(
          workoutId: 'w-$slug',
          focus: WorkoutFocus.fullBody,
          difficulty: ExerciseDifficulty.beginner,
          sortOrder: order,
          slug: slug,
          workoutReleaseId: 'r-$slug',
          estimatedDurationSeconds: 600,
          title: slug,
          area: area,
        );

    final sevenAreas = <FreeWorkoutListing>[
      for (final (index, area) in <WorkoutArea>[
        WorkoutArea.shoulderBack,
        WorkoutArea.glute,
        WorkoutArea.leg,
        WorkoutArea.chest,
        WorkoutArea.forearm,
        WorkoutArea.arm,
        WorkoutArea.abs,
      ].indexed)
        row('${area.wireValue}-beginner', area, index + 1),
    ];

    List<String> tabOrder(WidgetTester tester) {
      final tabs = find.descendant(
        of: find.byKey(const Key('home-area-tabs')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith('home-area-'),
        ),
      );
      return <String>[
        for (final element in tabs.evaluate())
          (element.widget.key! as ValueKey<String>).value,
      ];
    }

    testWidgets('seven body-focus tabs in the built-in order (no section)', (
      tester,
    ) async {
      h = harness(
        levels: false,
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => sevenAreas,
          ),
        ],
      );
      // 1400 dp wide: the lazily built tab row holds all seven tabs.
      await pumpAt(
        tester,
        AzmRoutes.homePath,
        locale: AzmLocales.arabic,
        size: const Size(3675, 2400),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-area-tabs')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tabOrder(tester), <String>[
        'home-area-abs-tab',
        'home-area-arm-tab',
        'home-area-forearm-tab',
        'home-area-chest-tab',
        'home-area-leg-tab',
        'home-area-glute-tab',
        'home-area-shoulderBack-tab',
      ]);
      expect(find.text('الساعد'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-area-glute-tab')));
      await tester.pumpAndSettle();
      expect(find.text('glute-beginner'), findsOneWidget);
    });

    testWidgets('the sections order the carousel and the tabs; a failed '
        'section read falls back', (tester) async {
      h = harness(
        levels: false,
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => sevenAreas,
          ),
        ],
      );
      h.backend.homeSections = ProgramListingFixtures.homeSectionRows()
        ..last['items'] = <Map<String, dynamic>>[
          <String, dynamic>{'sort_order': 1, 'workout_area': 'glute'},
          <String, dynamic>{'sort_order': 2, 'workout_area': 'abs'},
        ];
      await pumpAt(tester, AzmRoutes.homePath, size: const Size(3675, 2400));
      final cards = find.descendant(
        of: find.byKey(const Key('home-challenges')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'home-challenge-cta-',
              ),
        ),
      );
      expect(
        (cards.evaluate().first.widget.key! as ValueKey<String>).value,
        'home-challenge-cta-${MockBackend.gatedProgramReleaseId}',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-area-tabs')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tabOrder(tester).take(3), <String>[
        'home-area-glute-tab',
        'home-area-abs-tab',
        'home-area-arm-tab',
      ]);
    });

    testWidgets('no section read: the carousel keeps sort_order', (
      tester,
    ) async {
      h = harness(levels: false);
      h.backend
        ..homeSections = ProgramListingFixtures.homeSectionRows()
        ..failNextWithKind(
          MockOperation.fetchContentSections,
          AzmErrorKind.network,
        );
      await pumpAt(tester, AzmRoutes.homePath);
      final cards = find.descendant(
        of: find.byKey(const Key('home-challenges')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'home-challenge-cta-',
              ),
        ),
      );
      expect(
        (cards.evaluate().first.widget.key! as ValueKey<String>).value,
        'home-challenge-cta-${MockBackend.knownProgramReleaseId}',
      );
    });
  });
}
