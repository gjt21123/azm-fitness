import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// CL1b (RFC-0009 §I; 1.8.0 `p016`, `p141`, `p065`): the challenge list
/// with its goal tabs and the "Customised for you" card, the plan with the
/// absolute level and its picker, the "starts at day 1" sheet, and Home's
/// body focus with the seven area tabs, in Arabic RTL and English LTR at
/// 100 % and 200 % on a 360 × 780 dp phone. Rendered on Windows
/// (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  FreeWorkoutListing row(WorkoutArea area, ExerciseDifficulty level, int n) =>
      FreeWorkoutListing(
        workoutId: 'w-${area.wireValue}-$n',
        focus: WorkoutFocus.fullBody,
        difficulty: level,
        sortOrder: n,
        slug: '${area.wireValue}-${level.wireValue}',
        workoutReleaseId: 'r-${area.wireValue}-$n',
        estimatedDurationSeconds: 900 + n * 300,
        title: '${area.wireValue} ${level.wireValue}',
        area: area,
        exerciseCount: 12 + n,
      );

  final sevenAreas = <FreeWorkoutListing>[
    for (final area in <WorkoutArea>[
      WorkoutArea.abs,
      WorkoutArea.arm,
      WorkoutArea.forearm,
      WorkoutArea.chest,
      WorkoutArea.leg,
      WorkoutArea.glute,
      WorkoutArea.shoulderBack,
    ])
      for (final (index, level) in ExerciseDifficulty.filterable.indexed)
        row(area, level, index + 1),
  ];

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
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

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/cl1b_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('CL1b ($l, $s %)', () {
        setUp(() {
          final clock = ManualWorkoutClock();
          h = WorkoutHarness(
            clock: clock,
            backend: MockBackend(programLevels: true, clock: () => clock.now()),
            overrides: <Override>[
              freeWorkoutListingsProvider.overrideWith(
                (ref, locale) async => sevenAreas,
              ),
            ],
          );
        });
        tearDown(() => h.dispose());

        testWidgets('challenge list, tabs and the for-you card (p016)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await go(tester, AzmRoutes.programsPath);
          await shot('challenge_list_${l}_$s');
        });

        testWidgets('level picker on the enrolled plan (p141)', (tester) async {
          await h.enroll();
          await pumpApp(tester, locale, textScale: scale);
          await go(
            tester,
            programScheduleLocation(MockBackend.knownProgramReleaseId),
          );
          await tester.tap(find.byKey(const Key('program-level-entry')));
          await tester.pumpAndSettle();
          await shot('level_picker_${l}_$s');
        });

        testWidgets('switch with progress: the day-1 sheet', (tester) async {
          final enrollment = await h.enroll();
          final started = await h.backend.startWorkout(
            clientSessionId: '7d6c5b4a-0000-4000-8000-000000000091',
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
          await pumpApp(tester, locale, textScale: scale);
          await go(
            tester,
            programScheduleLocation(MockBackend.knownProgramReleaseId),
          );
          await tester.tap(find.byKey(const Key('program-level-entry')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const Key('program-level-option-intermediate')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('program-level-done')));
          await tester.pumpAndSettle();
          await shot('level_switch_sheet_${l}_$s');
        });

        testWidgets('Home body focus, seven tabs (p065)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await tester.scrollUntilVisible(
            find.byKey(const Key('home-area-tabs')),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          // PI2's sections moved the tabs: scroll them clear of the bottom bar
          // at 200 % before reaching the last tab.
          await tester.ensureVisible(find.byKey(const Key('home-area-tabs')));
          await tester.pumpAndSettle();
          await tester.drag(
            find.byKey(const Key('home-area-tabs')),
            Offset(l == 'ar' ? 600 : -600, 0),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const Key('home-area-glute-tab')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('home-area-glute-tab')));
          await tester.pumpAndSettle();
          await shot('home_body_focus_${l}_$s');
        });
      });
    }
  }
}
