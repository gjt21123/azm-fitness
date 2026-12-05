import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_scale.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';
import '../../../support/workout_test_harness.dart';

/// DR5 (PAR2 row DR5, D-060 Q2/Q4): the programme day's header is «اليوم N»
/// with minutes and exercises, the rest behind ⓘ; the free preview has no
/// handle or ⇄ and folds to three rows across its sections; the edit plan's
/// note is behind ⓘ; get ready has no back disc; the player's bar and the
/// preview rows follow the width rule; a name wraps between words only.
void main() {
  late WorkoutHarness h;

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';

  Override catalog() => replaceCatalogProvider.overrideWith(
    (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
  );

  setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    Size size = const Size(1264, 2736),
    double ratio = 476 / 160,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> openDay(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    Size size = const Size(1264, 2736),
    double ratio = 476 / 160,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale, size: size, ratio: ratio);
    await go(tester, workoutPreviewLocation(Fixture.dayTwo));
  }

  group('programme day (p022)', () {
    testWidgets('«Day N» with minutes and exercises only; ⓘ holds the '
        'programme, its level and the notes', (tester) async {
      await openDay(tester);
      expect(find.text('Day 2'), findsOneWidget);
      expect(key('workout-preview-subtitle'), findsNothing);
      expect(key('workout-preview-level'), findsNothing);
      expect(key('workout-preview-intro'), findsNothing);
      expect(find.text('15 min'), findsOneWidget);
      expect(find.text('3 exercises'), findsOneWidget);

      await tap(tester, 'workout-preview-about');
      expect(key('workout-preview-about-sheet'), findsOneWidget);
      expect(find.text('About this day'), findsOneWidget);
      await tap(tester, 'workout-preview-about-done');
      expect(key('workout-preview-about-sheet'), findsNothing);
    });

    testWidgets('every row keeps its handle and ⇄, and the list is not '
        'folded', (tester) async {
      await openDay(tester);
      expect(
        find.byKey(
          const Key('workout-preview-handle-$warmUpItem'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const Key('workout-preview-substitute-$warmUpItem'),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('workout-preview-show-all'), skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('Arabic: «اليوم 2» and the ⓘ sheet in Arabic', (tester) async {
      await openDay(tester, locale: AzmLocales.arabic);
      expect(find.text('اليوم 2'), findsOneWidget);
      await tap(tester, 'workout-preview-about');
      expect(find.text('عن هذا اليوم'), findsOneWidget);
    });

    testWidgets('the rows follow the width rule: 91 × 79 media at 425 dp', (
      tester,
    ) async {
      Size media() => tester.getSize(
        find
            .descendant(
              of: key('workout-preview-item-$warmUpItem'),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      await openDay(tester);
      // The capture is 424.87 dp wide (1264 px at 2.975), a factor of
      // 0.9997.
      expect(media().width, closeTo(91, 0.1));
      expect(media().height, closeTo(79, 0.1));
    });

    testWidgets('at 360 dp the media shrink by 360 / 425', (tester) async {
      await openDay(tester, size: const Size(1080, 2340), ratio: 3);
      final factor = AzmScale.forWidth(360).factor;
      final size = tester.getSize(
        find
            .descendant(
              of: key('workout-preview-item-$warmUpItem'),
              matching: find.byType(SizedBox),
            )
            .first,
      );
      expect(size.width, closeTo(91 * factor, 0.01));
      expect(size.height, closeTo(79 * factor, 0.01));
    });
  });

  group('free preview (p093, p075)', () {
    testWidgets('no handle or ⇄; three rows across sections, then Show all', (
      tester,
    ) async {
      await pumpApp(tester, AzmLocales.english);
      await go(
        tester,
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.fullBodyAReleaseId,
        ),
      );
      for (final prefix in <String>[
        'workout-preview-handle-',
        'workout-preview-substitute-',
      ]) {
        expect(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith(prefix),
            skipOffstage: false,
          ),
          findsNothing,
        );
      }
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'workout-preview-item-',
            ),
        skipOffstage: false,
      );
      expect(rows, findsNWidgets(3));
      await tester.scrollUntilVisible(
        key('workout-preview-show-all'),
        150,
        scrollable: find
            .descendant(
              of: key('workout-preview'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tap(tester, 'workout-preview-show-all');
      expect(rows.evaluate().length, greaterThan(3));
    });
  });

  group('edit plan (p026)', () {
    testWidgets('the note is behind ⓘ; the steppers are 24 dp squares', (
      tester,
    ) async {
      await openDay(tester);
      await tap(tester, 'workout-preview-edit');
      expect(find.textContaining('this phone'), findsNothing);
      await tap(tester, 'workout-edit-about');
      expect(key('workout-edit-about-sheet'), findsOneWidget);
      expect(find.text('About your changes'), findsOneWidget);
      Navigator.of(tester.element(key('workout-edit-about-sheet'))).pop();
      await tester.pumpAndSettle();
      final square = find.descendant(
        of: key('workout-edit-increase-$warmUpItem'),
        matching: find.byType(Material),
      );
      expect(tester.getSize(square.first), const Size.square(24));
    });
  });

  group('player', () {
    testWidgets('get ready has no back disc (p094); the exercise keeps it', (
      tester,
    ) async {
      h.dispose();
      h = WorkoutHarness(getReadySeconds: 10, overrides: <Override>[catalog()]);
      await openDay(tester);
      await tap(tester, 'workout-start');
      expect(key('player-get-ready'), findsOneWidget);
      expect(key('player-abandon'), findsNothing);
      await tap(tester, 'player-start-now');
      expect(key('player-abandon'), findsOneWidget);
      await h.settle();
      h.dispose();
    });

    testWidgets('the control bar is 74 dp at 425 dp and the ✓ pill about '
        '205 dp (p139)', (tester) async {
      await openDay(tester);
      await tap(tester, 'workout-start');
      for (var i = 0; i < 60; i++) {
        h.clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      final pill = tester.getSize(key('player-log-set'));
      expect(pill.height, closeTo(74, 0.1));
      expect(pill.width, closeTo(205, 1));
      await h.settle();
      h.dispose();
    });
  });

  group('WholeWordText (PF7-F04)', () {
    testWidgets('a word wider than the column shrinks instead of breaking', (
      tester,
    ) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 60,
              child: WholeWordText(
                'Bodyweight Squat',
                style: TextStyle(fontSize: 34),
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('Bodyweight Squat'));
      expect(text.style!.fontSize, lessThan(34));
    });

    testWidgets('a name whose words fit keeps its size', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 400,
              child: WholeWordText(
                'Bodyweight Squat',
                style: TextStyle(fontSize: 17),
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('Bodyweight Squat'));
      expect(text.style!.fontSize, 17);
    });
  });
}
