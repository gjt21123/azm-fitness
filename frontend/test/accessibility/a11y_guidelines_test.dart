import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:azm_app/core/mocks/mock_backend.dart';

import '../support/workout_test_harness.dart';

/// S20: no session before this one ran a screen-reader/contrast/touch-target
/// pass. This uses Flutter's own accessibility guideline checkers
/// (`meetsGuideline`) rather than a manual review, against real routed
/// screens on the contract mocks, in both locales where the check is
/// direction-sensitive.
///
/// Findings that trace back to a token in the frozen `AzmTokens`/theme
/// files are recorded, not fixed here (S20's allowed paths exclude
/// `app/theme/*`); anything else found and fixable within a presentation
/// widget is fixed alongside its check below.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    // PF4 (PAR1-Q2): AZM's state cards sit under the challenge carousel
    // now; a tall view (360 × 2000 dp) builds the whole lazy Home.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    if (locale != null) {
      h.container.read(localeControllerProvider.notifier).select(locale);
    }
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets(
      'Home (no enrollment) meets tap-target and label guidelines ($label)',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpApp(tester, locale: locale);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    testWidgets(
      'the four-tab shell meets tap-target and label guidelines ($label)',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpApp(tester, locale: locale);

        for (final path in AzmRoutes.shellBranches) {
          h.container.read(routerProvider).go(path);
          await tester.pumpAndSettle();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }
        handle.dispose();
      },
    );
  }

  // S20 found this failing (recorded, not fixed, in docs/handoffs/S20-qa.md):
  // `AzmTokens.action` (#FF3B30) as a text/label color on a light surface
  // measured 3.39:1 here (Home's "Browse programs" text button), below the
  // WCAG AA 4.5:1 minimum for body-sized text; confirmed systemic (the same
  // token also failed as the shell nav's selected-tab label). D-023 (owner,
  // 2026-09-10) replaced `AzmTokens.action` with `#D32F2F` (4.76:1 on
  // `azm.surface`) precisely to fix this; session SDA applied the token
  // change and un-skipped this assertion as the passing proof of the fix.
  testWidgets('Home text meets the minimum contrast guideline', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  // --- SF0 -----------------------------------------------------------------
  //
  // DEF-02 and DEF-03, both from the owner's emulator field test of
  // 2026-09-10 and both invisible to the suite until now: no test and no
  // golden had ever rendered a *selected* onboarding option, and nothing had
  // ever rendered any screen under `AzmTheme.dark()`.

  Future<void> goDark(WidgetTester tester) async {
    await h.container
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
      reason: 'the dark assertions below must actually run in dark',
    );
  }

  Future<void> pumpOnboardingWithASelectedOption(WidgetTester tester) async {
    h.dispose();
    h = WorkoutHarness(backend: MockBackend(onboarded: false));
    await pumpApp(tester, locale: AzmLocales.english);

    // The first question is age eligibility; tapping "Yes" is the cheapest
    // way to put an option into its selected state, which is the state that
    // measured 1.07:1 in the field (DEF-02). RP5's selected option is the
    // reference's white label on the blue gradient (d005).
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
  }

  testWidgets('a selected onboarding option meets contrast (light)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpOnboardingWithASelectedOption(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('a selected onboarding option meets contrast (dark)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpOnboardingWithASelectedOption(tester);
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('Home with a weekly goal meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    expect(find.byKey(const Key('home-no-enrollment')), findsNothing);
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('the settings hub meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('the exercise catalog meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('an exercise detail meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.exercisesPath}/$_knownExerciseReleaseId');
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('a program schedule meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(
          '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}'
          '/${AzmRoutes.programSchedulePath}',
        );
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  // --- DS2 -----------------------------------------------------------------
  //
  // DS2 moved every screen's text onto the theme's roles and the repeated
  // pills, cards, stat tiles, rows and buttons onto `core/ui/`. These add
  // the dark passes the DS1 handoff asked for on the screens those
  // components landed in: Home before enrollment (suggested card and its
  // "suits you" pill), the Programs catalog and detail (pills, the
  // prominent enroll button) and Progress with data (the stat tiles).

  testWidgets('Home without an enrollment meets contrast in dark', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('the program catalog meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('a program detail meets contrast in dark', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-enroll')), findsOneWidget);
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('Progress with an enrollment meets contrast in dark', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
    await goDark(tester);

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}

/// The bodyweight-squat release the mock catalog always carries.
const String _knownExerciseReleaseId = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
