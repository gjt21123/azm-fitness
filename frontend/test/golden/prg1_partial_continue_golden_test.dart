import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// PRG1 (RFC-0010 §C.5; 1.8.0 `p074`): History with a partial row ("Partly
/// done · x% done"), the free workout's preview opened from it with
/// "Continue · x% done" and "Restart" (also at 200 %), and the summary's
/// quit verdict ("Saved as x% done", "Not saved"). Arabic RTL and English
/// LTR at a 360 × 780 dp phone. Rendered on Windows (`flutter.yml` golden
/// policy); no PNG is committed from Linux.
final DateTime _now = DateTime.utc(2026, 10, 20, 9);

void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<WorkoutSessionSummary> seedPartial() async {
    const id = 'prg1-golden';
    final start = await h.backend.startFreeWorkout(
      clientSessionId: id,
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: _now.subtract(const Duration(minutes: 30)),
    );
    final first = start.exercises.reduce(
      (a, b) => a.sortOrder < b.sortOrder ? a : b,
    );
    await h.backend.recordSetLogs(
      clientSessionId: id,
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: '$id-set',
          sessionExerciseId: first.sessionExerciseId,
          setNumber: 1,
          completionState: SetCompletionState.completed,
          performedAt: _now.subtract(const Duration(minutes: 25)),
          reps: 10,
        ),
      ],
    );
    await h.backend.abandonWorkout(
      clientSessionId: id,
      finishedAt: _now.subtract(const Duration(minutes: 15)),
      activeDurationSeconds: 540,
    );
    return (await h.backend.fetchSessionHistory()).single;
  }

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

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/prg1_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('PRG1 ($l)', () {
      setUp(
        () => h = WorkoutHarness(
          clock: ManualWorkoutClock(start: _now),
          overrides: <Override>[nowProvider.overrideWithValue(_now.toLocal())],
        ),
      );
      tearDown(() => h.dispose());

      testWidgets('history with a partial row', (tester) async {
        final source = await seedPartial();
        await pumpApp(tester, locale);
        go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(Key('history-status-${source.id}')),
        );
        await tester.pumpAndSettle();
        await shot('history_partial_${l}_100');
      });

      for (final scale in <double>[1, 2]) {
        final percent = (scale * 100).round();
        testWidgets('the preview from History at $percent %', (tester) async {
          final source = await seedPartial();
          await pumpApp(tester, locale, textScale: scale);
          go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
          await tester.pumpAndSettle();
          final row = find.byKey(Key('history-session-${source.id}'));
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          await tester.tap(row);
          await tester.pumpAndSettle();
          await shot('preview_continue_${l}_$percent');
        });
      }

      testWidgets('DR16 History resume at 425 dp with a back stack', (
        tester,
      ) async {
        final source = await seedPartial();
        await pumpApp(tester, locale);
        useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
        go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
        await tester.pumpAndSettle();
        final row = find.byKey(Key('history-session-${source.id}'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(h.container.read(routerProvider).canPop(), isTrue);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byKey(const Key('workout-preview-footer')), findsOneWidget);
        await shot('dr16_history_resume_${l}_425');
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byKey(Key('history-session-${source.id}')), findsOneWidget);
      });

      for (final withSet in <bool>[true, false]) {
        final name = withSet ? 'saved' : 'not_saved';
        testWidgets('the summary verdict: $name', (tester) async {
          // The player's manual clock, which the default harness's mock
          // follows from the fixture's start day.
          h.dispose();
          h = WorkoutHarness();
          await pumpApp(tester, locale);
          await h.startDayTwo();
          await h.controller.flush();
          h.tick(const Duration(seconds: 30));
          if (withSet) {
            await h.controller.logSet(reps: 10);
          } else {
            await h.controller.skipSet();
          }
          // The quit sheet counts as asked: no sheet over the summary.
          await h.controller.abandon();
          go(workoutSummaryLocation);
          await tester.pumpAndSettle();
          await shot('summary_${name}_${l}_100');
        });
      }
    });
  }
}
