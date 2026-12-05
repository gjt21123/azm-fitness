import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

void main() {
  late WorkoutHarness h;
  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> start(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await h.startDayTwo();
    // Skip the one-set warmup, leaving the fixture's two-set straight
    // exercise. Skipped work must never inflate the overlay's count.
    await h.controller.skipSet();
    expect(h.workout!.currentExerciseSets, hasLength(2));
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    h.container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final (locale, zero, one, direction) in [
    (
      AzmLocales.english,
      'No exercises done yet',
      '1 exercise done!',
      TextDirection.ltr,
    ),
    (
      AzmLocales.arabic,
      'لم تُنجز أي تمرين بعد',
      'أنجزت تمرينًا واحدًا!',
      TextDirection.rtl,
    ),
  ]) {
    Future<void> expectOverlay(WidgetTester tester, String text) async {
      await tap(tester, 'player-abandon');
      final overlay = find.byKey(const Key('quit-overlay'));
      expect(overlay, findsOneWidget);
      expect(Directionality.of(tester.element(overlay)), direction);
      expect(
        find.descendant(
          of: find.byKey(const Key('quit-overlay-done')),
          matching: find.text(text, findRichText: true),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tap(tester, 'quit-continue');
    }

    testWidgets('narrow quit actions at 200% (${locale.languageCode})', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, locale);
      await tap(tester, 'player-abandon');
      // At 200% the optional spacer yields to the larger content.
      expect(
        tester.getTopLeft(find.byKey(const Key('quit-overlay-disc'))).dy,
        40,
      );
      for (final key in ['quit-continue', 'quit-restart', 'quit-later']) {
        final action = find.byKey(Key(key));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(action.hitTestable(), findsOneWidget);
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
        expect(tester.getBottomRight(action).dy, lessThanOrEqualTo(606));
      }
      expect(tester.takeException(), isNull);
      await h.settle();
    });

    testWidgets('two-set quit count is 0 then 1 (${locale.languageCode})', (
      tester,
    ) async {
      await start(tester, locale);
      await expectOverlay(tester, zero);
      await h.controller.logSet(reps: 10);
      await tester.pumpAndSettle();
      // A completed set qualifies a partial session, but not a completed
      // exercise. The overlay is checked while the between-set rest runs.
      await expectOverlay(tester, zero);
      h.controller.skipRest();
      await h.controller.logSet(reps: 10);
      await tester.pumpAndSettle();
      await expectOverlay(tester, one);
      await h.settle();
      h.dispose();
    });

    testWidgets('a skipped second set keeps count 0 and partial qualification '
        '(${locale.languageCode})', (tester) async {
      await start(tester, locale);
      await h.controller.logSet(reps: 10);
      h.controller.skipRest();
      await h.controller.skipSet();
      await tester.pumpAndSettle();
      await expectOverlay(tester, zero);
      await h.controller.abandon();
      await h.settle();
      expect(
        h.workout!.session.abandonResult!.status,
        WorkoutSessionStatus.partial,
      );
      h.dispose();
    });

    testWidgets('a circuit exercise counts once after both rounds '
        '(${locale.languageCode})', (tester) async {
      await start(tester, locale);
      // Skip the straight exercise too, then finish the first circuit
      // exercise in each round; the other circuit item remains skipped.
      await h.controller.skipSet();
      h.controller.skipRest();
      await h.controller.skipSet();
      h.controller.skipRest();
      expect(h.workout!.currentStep!.exerciseIndex, 2);
      expect(h.workout!.currentStep!.roundNumber, 1);
      await h.controller.logSet(reps: 10);
      await tester.pumpAndSettle();
      await expectOverlay(tester, zero);
      h.controller.skipRest();
      await h.controller.skipSet();
      h.controller.skipRest();
      expect(h.workout!.currentStep!.exerciseIndex, 2);
      expect(h.workout!.currentStep!.roundNumber, 2);
      await h.controller.logSet(reps: 10);
      await tester.pumpAndSettle();
      await expectOverlay(tester, one);
      await h.settle();
      h.dispose();
    });

    testWidgets('all skipped sets keep count 0 and do not qualify '
        '(${locale.languageCode})', (tester) async {
      await start(tester, locale);
      await h.controller.skipSet();
      h.controller.skipRest();
      await h.controller.skipSet();
      await tester.pumpAndSettle();
      await expectOverlay(tester, zero);
      await h.controller.abandon();
      await h.settle();
      expect(
        h.workout!.session.abandonResult!.status,
        WorkoutSessionStatus.abandoned,
      );
      h.dispose();
    });
  }
}
