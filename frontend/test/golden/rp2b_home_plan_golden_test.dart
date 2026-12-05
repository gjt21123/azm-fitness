import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// RP2b goldens (D-048, 1.8.0 `p002`, `p009`, `p010`, `p011`, `p012`,
/// `p015`, `p016`), Arabic RTL and English LTR at 100 %: the streak screen,
/// the weekly-goal editor and its first-day sheet, search browse and no
/// results, and the challenge list. PF4 adds Home's end (body focus, the
/// "Explore more" banner and the "Tell us" footer; `p007`) and the
/// filtered search list (`p014`). Rendered on Windows (flutter.yml golden
/// policy).
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<WorkoutHarness> pumpHome(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('streak screen ($label)', (tester) async {
      await pumpHome(tester, locale);
      await tapKey(tester, 'home-streak');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_streak_$label.png'),
      );
    });

    testWidgets('weekly-goal editor and first-day sheet ($label)', (
      tester,
    ) async {
      await pumpHome(tester, locale);
      await tapKey(tester, 'home-weekly-goal-edit');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_goal_editor_$label.png'),
      );
      await tapKey(tester, 'home-goal-first-day');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_goal_first_day_$label.png'),
      );
    });

    testWidgets('search browse and no results ($label)', (tester) async {
      await pumpHome(tester, locale);
      await tapKey(tester, 'home-search');
      // The caret blinks; the golden is taken without focus.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_search_browse_$label.png'),
      );
      await tester.enterText(find.byKey(const Key('search-field')), 'plank');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_search_no_results_$label.png'),
      );
    });

    testWidgets('PF4 Home end: explore more and tell us ($label)', (
      tester,
    ) async {
      await pumpHome(tester, locale);
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-tell-us')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('home')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.drag(find.byKey(const Key('home')), const Offset(0, -400));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/pf4_home_end_$label.png'),
      );
    });

    testWidgets('PF4 search filtered list ($label)', (tester) async {
      await pumpHome(tester, locale);
      await tapKey(tester, 'home-search');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tapKey(tester, 'search-level-beginner');
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/pf4_search_results_$label.png'),
      );
    });

    testWidgets('challenge list ($label)', (tester) async {
      final h = await pumpHome(tester, locale);
      h.container.read(routerProvider).go(AzmRoutes.programsPath);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/rp2b_challenge_list_$label.png'),
      );
    });
  }
}
