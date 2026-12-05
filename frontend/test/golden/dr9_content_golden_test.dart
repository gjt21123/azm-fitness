import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/content_backed.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR9 (PARITY-AUDIT-2 X10): goldens of the states no golden showed, over
/// the content AZM publishes (`backend/content`) instead of hand-made rows:
/// the twelve challenge programmes (`p016`–`p021`), the curated Discover
/// strips (`p088`–`p090`), a free 4-week map before enrolment and its
/// collapsed toolbar (`p040`, `p041`), Home after a workout (`p113`), and
/// onboarding's generating step (`d015`) and content-backed plan card
/// (`d016`).
///
/// Rendered at the 425 dp test phone width, 425 × 944 dp (D-060 Q2; the 1.8.0
/// captures are 1264 × 2808 px at density 476), in Arabic RTL and English
/// LTR at 100 %; the challenge list also at 200 %. Shadows are on
/// (`flutter_test_config.dart`). Rendered on Windows (`flutter.yml` golden
/// policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  final content = AzmContent.load();
  late WorkoutHarness h;

  /// 425 × 944 dp, the reference capture's size.
  const phone = Size(1275, 2832);

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
    Size size = phone,
  }) async {
    tester.view.physicalSize = size;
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
  }

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr9_$name.png'),
  );

  /// Scrolls Discover until the section [key] sits near the top, with its
  /// title (drawn above the keyed strip) still in view.
  Future<void> discoverTo(WidgetTester tester, String key) async {
    final scrollable = find
        .descendant(
          of: find.byKey(const Key('discover-content')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.byKey(Key(key))),
      alignment: 0.1,
    );
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR9 ($l)', () {
      setUp(() {
        final clock = ManualWorkoutClock();
        h = WorkoutHarness(
          clock: clock,
          backend: ContentMockBackend(content, clock: () => clock.now()),
        );
      });
      tearDown(() => h.dispose());

      for (final scale in const <double>[1, 2]) {
        final s = scale == 1 ? '100' : '200';
        testWidgets('the twelve challenges, top (p016, $s %)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          await go(tester, AzmRoutes.programsPath);
          await shot('challenges_top_${l}_$s');
        });
      }

      testWidgets('the twelve challenges, whole list (p017–p021)', (
        tester,
      ) async {
        // Tall enough for every card; the list is not scrolled.
        await pumpApp(tester, locale, size: const Size(1275, 12000));
        await go(tester, AzmRoutes.programsPath);
        await shot('challenges_all_$l');
      });

      for (final (key, name) in const <(String, String)>[
        ('discover-beginners', 'beginners'),
        ('discover-quick', 'quick'),
        ('discover-challenge', 'challenge'),
        ('discover-stretch', 'stretch'),
      ]) {
        testWidgets('Discover strip $name (p088–p090)', (tester) async {
          await pumpApp(tester, locale);
          await go(tester, AzmRoutes.exercisesPath);
          await discoverTo(tester, key);
          await shot('discover_${name}_$l');
        });
      }

      testWidgets('a free 4-week map before enrolment (p040)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(content.programReleaseId('full-body-28')),
        );
        await shot('map_free_$l');
      });

      testWidgets('the map with its toolbar collapsed (p041)', (tester) async {
        await pumpApp(tester, locale);
        await go(
          tester,
          programDetailLocation(content.programReleaseId('full-body-28')),
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
        await tester.pumpAndSettle();
        await shot('map_collapsed_$l');
      });

      testWidgets('Home after a workout today (p113)', (tester) async {
        final enrollment = await h.enroll();
        final started = await h.backend.startWorkout(
          clientSessionId: '7d6c5b4a-0000-4000-8000-0000000000d9',
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayOne,
          startedAt: h.clock.now(),
        );
        h.clock.advance(const Duration(minutes: 7));
        await h.backend.completeWorkout(
          clientSessionId: started.clientSessionId,
          finishedAt: h.clock.now(),
          activeDurationSeconds: 400,
        );
        await pumpApp(tester, locale);
        await shot('home_after_workout_$l');
      });

      testWidgets('onboarding: the plan is being made (d015)', (tester) async {
        final backend = ContentMockBackend(
          content,
          onboarded: false,
          clock: () => h.clock.now(),
        );
        h.dispose();
        h = WorkoutHarness(clock: h.clock, backend: backend);
        await pumpApp(tester, locale);
        await answerTo(tester, h.container, OnboardingStep.generating);
        // A third of the way through the ring's 3 s fill.
        await tester.pump(const Duration(milliseconds: 1000));
        await shot('onb_generating_$l');
        // Let the step finish so no animation outlives the test.
        await tester.pumpAndSettle();
      });

      testWidgets('onboarding: the content plan card (d016)', (tester) async {
        final backend = ContentMockBackend(
          content,
          onboarded: false,
          clock: () => h.clock.now(),
        );
        h.dispose();
        h = WorkoutHarness(clock: h.clock, backend: backend);
        await pumpApp(tester, locale);
        await answerTo(tester, h.container, OnboardingStep.planReady);
        await shot('onb_plan_customised_$l');
      });
    });
  }
}

/// Answers onboarding up to [step] through the controller (the RP5 golden
/// pattern): male, arm and abs, beginner, four days a week, every consent.
/// Arm and abs fall in two groups, so the plan rule picks the beginner
/// full-body template (`personal_plan_rule.dart`).
Future<void> answerTo(
  WidgetTester tester,
  ProviderContainer c,
  OnboardingStep step,
) async {
  c.read(onboardingFormControllerProvider.notifier)
    ..setAgeEligible(true)
    ..selectGender(AzmGender.male)
    ..toggleFocusArea(AzmFocusArea.arm)
    ..toggleFocusArea(AzmFocusArea.abs)
    ..selectFitnessLevel(FitnessLevel.beginner)
    ..selectTrainingDaysPerWeek(4)
    ..toggleConsent(LegalDocumentKind.terms)
    ..toggleConsent(LegalDocumentKind.privacy)
    ..toggleConsent(LegalDocumentKind.healthNotice);
  while (c.read(onboardingFormControllerProvider).currentStep != step) {
    c.read(onboardingFormControllerProvider.notifier).goNext();
    await tester.pump();
  }
  await tester.pump();
}
