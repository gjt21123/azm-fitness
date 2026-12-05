import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// PF2 (PAR1, D-054): the player and result parity rows through the real
/// router and the contract mocks — get ready in the lower part (p094), the
/// full-screen blue quit reasons (p103), the feel order in Arabic (p107),
/// "Next" to History (p112) and a sequence-locked day's preview (PRG2-F04).
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    Size? size,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 476 / 160;
      addTearDown(tester.view.reset);
    }
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> startDayTwo(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    Size? size,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale: locale, size: size);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tap(tester, 'workout-start');
  }

  // The captured phone: 1264 × 2736 px at 476 dpi (425 × 920 dp).
  const phone = Size(1264, 2736);

  testWidgets('get ready (p094): the title, name and ring sit in the lower '
      'part of the screen, as measured', (tester) async {
    h = WorkoutHarness(getReadySeconds: 15);
    await startDayTwo(tester, size: phone);
    expect(find.byKey(const Key('player-get-ready')), findsOneWidget);
    final height = tester.view.physicalSize.height / 476 * 160;
    final title = tester.getTopLeft(find.text('READY TO GO!'));
    final ring = tester.getCenter(
      find.byKey(const Key('player-get-ready-seconds')),
    );
    // p094: the title at 545–603 dp and the ring's centre at 796 dp of 920.
    expect(title.dy / height, inInclusiveRange(0.52, 0.66));
    expect(ring.dy / height, inInclusiveRange(0.80, 0.92));
    h.dispose();
  });

  testWidgets('get ready at 200 % text on a small phone scrolls instead of '
      'overflowing', (tester) async {
    h = WorkoutHarness(getReadySeconds: 15);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await h.enroll();
    await pumpApp(tester, size: const Size(1080, 1920));
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    // PF7 fixed PF2-F02: the preview no longer overflows here.
    expect(tester.takeException(), isNull);
    await tap(tester, 'workout-start');
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('player-get-ready')), findsOneWidget);
    h.dispose();
  });

  testWidgets('quit reasons (p103): a full-screen translucent overlay, the '
      'six reasons and "Quit ›" right under them', (tester) async {
    h = WorkoutHarness();
    await startDayTwo(tester, size: phone);
    await tap(tester, 'player-abandon');
    await tap(tester, 'quit-later');
    final overlay = find.byKey(const Key('quit-reasons-overlay'));
    expect(overlay, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final screen = tester.getRect(find.byKey(const Key('workout-player')));
    expect(tester.getRect(overlay), screen, reason: 'full screen');
    final decoration =
        tester.widget<DecoratedBox>(overlay).decoration as BoxDecoration;
    final colors = (decoration.gradient! as LinearGradient).colors;
    expect(colors.every((c) => c.a < 1 && c.a > 0.9), isTrue);
    // DR8 (PAR1-Q3): three reasons first, 75 dp tiles 20 dp apart, and
    // "Quit ›" right under the third.
    final looking = tester.getRect(
      find.byKey(const Key('feedback-quit-just_looking')),
    );
    final hard = tester.getRect(
      find.byKey(const Key('feedback-quit-too_hard')),
    );
    expect(looking.height, greaterThanOrEqualTo(75));
    expect(hard.top - looking.bottom, closeTo(20, 0.5));
    expect(find.byKey(const Key('feedback-quit-other')), findsNothing);
    final third = tester.getRect(
      find.byKey(const Key('feedback-quit-dont_know_how')),
    );
    var quit = tester.getRect(find.byKey(const Key('feedback-quit-skip')));
    expect(quit.top - third.bottom, lessThan(16));
    expect(quit.right, greaterThan(screen.width / 2), reason: 'at the end');
    // "More" shows the other three (D-056 Q3 keeps six).
    await tap(tester, 'feedback-quit-more');
    expect(find.byKey(const Key('feedback-quit-more')), findsNothing);
    final other = tester.getRect(find.byKey(const Key('feedback-quit-other')));
    quit = tester.getRect(find.byKey(const Key('feedback-quit-skip')));
    expect(quit.top - other.bottom, lessThan(16));
    expect(find.byKey(const Key('feedback-quit-pain')), findsOneWidget);
    expect(find.byKey(const Key('feedback-quit-no_time')), findsOneWidget);
    // The arrow resumes.
    await tap(tester, 'quit-reasons-back');
    expect(h.workout!.phase, WorkoutPhase.activeWork);
    h.dispose();
  });

  testWidgets('quit reasons in Arabic: mirrored, "Quit ›" at the left end', (
    tester,
  ) async {
    h = WorkoutHarness();
    await startDayTwo(tester, locale: AzmLocales.arabic, size: phone);
    await tap(tester, 'player-abandon');
    await tap(tester, 'quit-later');
    final quit = tester.getRect(find.byKey(const Key('feedback-quit-skip')));
    expect(quit.left, lessThan(200));
    expect(find.text('خروج'), findsWidgets);
    await tap(tester, 'feedback-quit-skip');
    await h.settle();
    expect(h.workout!.isRunning, isFalse);
    h.dispose();
  });

  testWidgets('result (p107, p112): the Arabic faces read too easy at the '
      'start (right); Next opens History', (tester) async {
    h = WorkoutHarness();
    await startDayTwo(tester, locale: AzmLocales.arabic);
    for (var i = 0; i < 16; i++) {
      final step = h.workout?.currentStep;
      if (step == null || !h.workout!.isRunning) break;
      if (step.isRest) {
        h.controller.skipRest();
      } else {
        await h.controller.logSet(
          reps: step.isTimed ? null : 10,
          durationSeconds: step.isTimed ? step.durationSeconds : null,
        );
      }
      await tester.pumpAndSettle();
    }
    await h.settle();
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.completed);
    final summary = find
        .descendant(
          of: find.byKey(const Key('workout-summary')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('feedback-feel-too_easy')),
      200,
      scrollable: summary,
    );
    final easy = tester.getCenter(
      find.byKey(const Key('feedback-feel-too_easy')),
    );
    final hard = tester.getCenter(
      find.byKey(const Key('feedback-feel-too_hard')),
    );
    expect(easy.dx, greaterThan(hard.dx), reason: 'RTL start is the right');
    expect(
      find.text('تساعدنا إجابتك على اقتراح تمارين تناسبك.'),
      findsOneWidget,
    );
    await tap(tester, 'summary-done');
    await h.settle();
    await tester.pumpAndSettle();
    expect(location(), AzmRoutes.historyAfterWorkoutLocation());
    h.dispose();
  });

  testWidgets('PRG2-F04: a day locked by sequence shows "Locked" and no '
      'Start; the day before it starts', (tester) async {
    h = WorkoutHarness();
    h.backend.enforceSequentialUnlock = true;
    await h.enroll();
    await pumpApp(tester);
    go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-start-locked')), findsWidgets);
    expect(find.byKey(const Key('workout-start')), findsNothing);
    expect(find.text('Finish the days before this one first'), findsWidgets);

    go(workoutPreviewLocation(Fixture.dayOne));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-start-locked')), findsNothing);
    expect(find.byKey(const Key('workout-start')), findsWidgets);
    h.dispose();
  });
}
