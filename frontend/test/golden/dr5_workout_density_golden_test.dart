import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/rx1_catalog.dart';
import '../support/workout_test_harness.dart';

/// DR5 (PAR2 row DR5, D-060 Q2/Q4): the workout screens at the 1.8.0
/// capture width, 425 dp, where the reference's dp apply unscaled, so each
/// golden can be laid beside its capture: the programme-day preview
/// (`p022`), the free preview (`p093`) and its fold (`p075`), the edit plan
/// (`p026`), the replace sheet (`p027`) and its filter (`p028`), the info
/// sheet (`p029`), get ready (`p094`), the timed and the reps player
/// (`p097`, `p139`), rest (`p098`) and the custom add sheet (`p077`); the
/// preview and the player also at 360 dp (the width rule shrinks them) and
/// at 200 % on 360 dp (PF7-F04: names wrap between words). Arabic RTL and
/// English LTR. Rendered on Windows (`flutter.yml` golden policy); no PNG
/// is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';

  late WorkoutHarness h;

  Override catalog() => replaceCatalogProvider.overrideWith(
    (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
  );

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    AzmGoldenWidth width = AzmGoldenWidth.capture,
    double textScale = 1,
  }) async {
    useAzmGoldenWidth(tester, width);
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

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> second(WidgetTester tester, [int seconds = 1]) async {
    for (var i = 0; i < seconds; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
  }

  Future<void> day(
    WidgetTester tester,
    Locale locale, {
    AzmGoldenWidth width = AzmGoldenWidth.capture,
    double textScale = 1,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale, width: width, textScale: textScale);
    await go(tester, workoutPreviewLocation(Fixture.dayTwo));
  }

  Future<void> start(
    WidgetTester tester,
    Locale locale, {
    AzmGoldenWidth width = AzmGoldenWidth.capture,
  }) async {
    await day(tester, locale, width: width);
    await tap(tester, 'workout-start');
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr5_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR5 at 425 dp ($l)', () {
      setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
      tearDown(() => h.dispose());

      testWidgets('programme-day preview (p022)', (tester) async {
        await day(tester, locale);
        await shot('preview_${l}_425');
      });

      testWidgets('programme-day preview scrolled (p023)', (tester) async {
        await day(tester, locale);
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        await shot('preview_scrolled_${l}_425');
      });

      testWidgets('edit plan (p026)', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await shot('edit_${l}_425');
      });

      testWidgets('replace sheet (p027)', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await shot('replace_sheet_${l}_425');
      });

      testWidgets('replace filter (p028)', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tap(tester, 'replace-filter');
        await shot('replace_filter_${l}_425');
      });

      testWidgets('info sheet from the edit plan (p029)', (tester) async {
        await day(tester, locale);
        await tap(tester, 'workout-preview-edit');
        final row = find.byKey(const Key('workout-edit-item-$warmUpItem'));
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getTopLeft(row) + const Offset(20, 20));
        await tester.pumpAndSettle();
        await shot('info_sheet_${l}_425');
      });

      testWidgets('get ready (p094)', (tester) async {
        h.dispose();
        h = WorkoutHarness(
          getReadySeconds: 15,
          overrides: <Override>[catalog()],
        );
        await start(tester, locale);
        await second(tester, 3);
        await shot('get_ready_${l}_425');
        await h.settle();
        h.dispose();
      });

      testWidgets('player, timed set (p097)', (tester) async {
        await start(tester, locale);
        await second(tester, 30);
        await shot('player_timed_${l}_425');
        await h.settle();
        h.dispose();
      });

      testWidgets('player, reps set (p139)', (tester) async {
        await start(tester, locale);
        await second(tester, 60);
        await shot('player_reps_${l}_425');
        await h.settle();
        h.dispose();
      });

      testWidgets('rest (p098)', (tester) async {
        await start(tester, locale);
        await second(tester, 60);
        await tap(tester, 'player-log-set');
        await shot('rest_${l}_425');
        await h.settle();
        h.dispose();
      });

      testWidgets('custom add sheet (p077)', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.customWorkoutEditLocation());
        final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
        await tap(tester, 'custom-add-toggle-recommended-$squat');
        await shot('custom_add_${l}_425');
      });
    });

    group('DR5 free at 425 dp ($l)', () {
      setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
      tearDown(() => h.dispose());

      Future<void> free(WidgetTester tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.fullBodyAReleaseId,
          ),
        );
      }

      testWidgets('free preview (p093)', (tester) async {
        await free(tester);
        await shot('free_preview_${l}_425');
      });

      testWidgets('free preview folded (p075)', (tester) async {
        await free(tester);
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -420),
        );
        await tester.pumpAndSettle();
        await shot('free_folded_${l}_425');
      });
    });

    group('DR5 at 360 dp ($l)', () {
      setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
      tearDown(() => h.dispose());

      testWidgets('programme-day preview, shrunk by the width rule', (
        tester,
      ) async {
        await day(tester, locale, width: AzmGoldenWidth.narrow);
        await shot('preview_${l}_360');
      });

      testWidgets('preview at 200 %: names wrap between words (PF7-F04)', (
        tester,
      ) async {
        await day(tester, locale, width: AzmGoldenWidth.narrow, textScale: 2);
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -900),
        );
        await tester.pumpAndSettle();
        await shot('preview_${l}_360_200');
      });

      testWidgets('player, reps set, shrunk by the width rule', (tester) async {
        await start(tester, locale, width: AzmGoldenWidth.narrow);
        await second(tester, 60);
        await shot('player_reps_${l}_360');
        await h.settle();
        h.dispose();
      });
    });
  }
}
