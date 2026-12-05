import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/content_backed.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// PI2b (PARITY-AUDIT PI2's Discover and search half, PI3's client part;
/// RFC-0009 §B.4, §C.3.4; 1.8.0 `p012`, `p087`–`p092`): Discover over the
/// curated sections (top, With equipment and stretching, the four combined
/// body-focus tiles), the arm & shoulder area page and the search browse
/// page with the workout types, in Arabic RTL and English LTR at 100 % and
/// 200 % on a 360 × 780 dp phone. DR9: over the published content
/// (`backend/content`), not hand-made rows. Rendered on Windows (`flutter.yml`
/// golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;
  final content = AzmContent.load();

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
    bool discover = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.backend.freeAccessUntil = DateTime.utc(2099);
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
    if (discover) {
      h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
    }
  }

  /// Scrolls Discover until [key] sits near the top of the screen.
  Future<void> scrollTo(WidgetTester tester, String key) async {
    final discover = find
        .descendant(
          of: find.byKey(const Key('discover-content')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      300,
      scrollable: discover,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.byKey(Key(key))),
      alignment: 0.02,
    );
    await tester.pumpAndSettle();
  }

  Future<void> shot(Finder finder, String name) =>
      expectLater(finder, matchesGoldenFile('goldens/pi2b_$name.png'));

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('PI2b ($l, $s %)', () {
        setUp(() {
          final clock = ManualWorkoutClock();
          // DR9 (PAR2 X10): the published content's listings, Discover
          // sections and topic pages (`test/support/content_backed.dart`).
          h = WorkoutHarness(
            clock: clock,
            backend: ContentMockBackend(content, clock: () => clock.now()),
          );
        });
        tearDown(() => h.dispose());

        testWidgets('Discover top: featured, picks, card (p087)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await shot(find.byType(AzmApp), 'discover_top_${l}_$s');
        });

        testWidgets('With equipment and stretching (p089, p090)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'discover-with-equipment');
          await shot(find.byType(AzmApp), 'discover_equipment_${l}_$s');
        });

        testWidgets('the combined body-focus tiles (p091)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'discover-body-focus');
          await shot(find.byType(AzmApp), 'discover_tiles_${l}_$s');
        });

        testWidgets('the arm & shoulder area page (p092)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await scrollTo(tester, 'discover-body-focus');
          await tester.tap(find.byKey(const Key('discover-group-armShoulder')));
          await tester.pumpAndSettle();
          await shot(find.byType(AzmApp), 'area_arm_shoulder_${l}_$s');
        });

        testWidgets('search browse with the workout types (p012)', (
          tester,
        ) async {
          await pumpApp(tester, locale, textScale: scale, discover: false);
          await tester.tap(find.byKey(const Key('home-search')));
          await tester.pumpAndSettle();
          // The field's caret blinks; the shot is of the browse page.
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await shot(find.byType(AzmApp), 'search_types_${l}_$s');
        });
      });
    }
  }
}
