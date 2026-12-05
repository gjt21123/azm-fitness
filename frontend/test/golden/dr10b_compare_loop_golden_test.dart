import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR10b (D-060 Q2, PAR2 rows DR3 and DR10): the compare loop's renders at
/// the reference's capture width, 425 dp (1264 × 2736 px at density 476),
/// where reference dp apply unscaled. Each shot sits beside its capture:
/// the welcome gate and the onboarding steps (1.3.2 d002–d017), the
/// account path's consent step, the programme map expanded and collapsed
/// (p040/p041), History (p072), and the topic and More pages (p076/p081).
/// Settings and its sub-pages already render at 425 dp in RP5b's goldens
/// (`rp5b_settings_180_golden_test.dart`). Arabic RTL and English LTR. Rendered on Windows (`flutter.yml` golden policy); no
/// PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr10b_${name}_425.png'),
  );

  Future<void> pump(
    WidgetTester tester,
    ProviderContainer c, {
    bool short = false,
  }) async {
    useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
    // A 425 × 400 dp window, so the mock's small plan scrolls past its hero
    // (as DR3's collapsed golden does at 360).
    if (short) tester.view.physicalSize = const Size(1264, 1190);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer container(Locale locale, MockBackend backend) {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  /// Answers up to [step] through the controller (as RP5's goldens do).
  Future<void> goToStep(
    WidgetTester tester,
    ProviderContainer c,
    OnboardingStep step, {
    bool consents = true,
  }) async {
    final form = c.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..toggleFocusArea(AzmFocusArea.arm)
      ..toggleFocusArea(AzmFocusArea.abs)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..selectTrainingDaysPerWeek(4);
    if (consents) {
      form
        ..toggleConsent(LegalDocumentKind.terms)
        ..toggleConsent(LegalDocumentKind.privacy)
        ..toggleConsent(LegalDocumentKind.healthNotice);
    }
    while (c.read(onboardingFormControllerProvider).currentStep != step) {
      form.goNext();
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR10 first impression at 425 dp ($l)', () {
      testWidgets('welcome gate', (tester) async {
        final c = container(locale, MockBackend());
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).restore();
        await pump(tester, c);
        await shot('welcome_$l');
      });

      for (final (step, name) in <(OnboardingStep, String)>[
        (OnboardingStep.gender, 'gender'),
        (OnboardingStep.focusAreas, 'focus'),
        (OnboardingStep.goal, 'goal'),
        (OnboardingStep.fitnessLevel, 'level'),
        (OnboardingStep.activityLevel, 'activity'),
        (OnboardingStep.weeklyGoal, 'weekly_goal'),
        (OnboardingStep.bodyMetrics, 'body'),
        (OnboardingStep.planReady, 'plan_ready'),
      ]) {
        testWidgets('onboarding $name', (tester) async {
          final c = container(locale, MockBackend(onboarded: false));
          addTearDown(c.dispose);
          await c.read(sessionControllerProvider.notifier).signIn();
          await pump(tester, c);
          await goToStep(tester, c, step);
          await shot('onboarding_${name}_$l');
        });
      }

      testWidgets('account consent step (DR10-F02)', (tester) async {
        final c = container(locale, MockBackend(onboarded: false));
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();
        await pump(tester, c);
        await goToStep(tester, c, OnboardingStep.consents, consents: false);
        c
            .read(onboardingFormControllerProvider.notifier)
            .toggleConsent(LegalDocumentKind.terms);
        await tester.pumpAndSettle();
        await shot('onboarding_consents_$l');
      });

      testWidgets('plan, customised', (tester) async {
        final backend = MockBackend(onboarded: false)
          ..programListingRows = const <ProgramListingRow>[
            ProgramListingRow(
              programId: 'c1000000-0000-4000-8000-0000000000aa',
              familyKey: 'personal-plan',
              level: 'beginner',
              personalLevel: 'beginner',
              personalFocus: 'full_body',
              publishedReleaseId: MockBackend.knownProgramReleaseId,
            ),
          ];
        final c = container(locale, backend);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();
        await pump(tester, c);
        await goToStep(tester, c, OnboardingStep.planReady);
        await shot('plan_customised_$l');
      });

      testWidgets('plan, error', (tester) async {
        final backend = MockBackend(onboarded: false)
          ..failNextWithKind(
            MockOperation.fetchProgramListingRows,
            AzmErrorKind.network,
          );
        final c = container(locale, backend);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();
        await pump(tester, c);
        await goToStep(tester, c, OnboardingStep.planReady);
        await shot('plan_error_$l');
      });
    });

    group('DR3 pushed pages at 425 dp ($l)', () {
      final now = DateTime.utc(2026, 10, 21, 9);
      late WorkoutHarness h;

      setUp(
        () => h = WorkoutHarness(
          backend: MockBackend(clock: () => now),
          overrides: <Override>[nowProvider.overrideWithValue(now)],
        ),
      );
      tearDown(() => h.dispose());

      Future<void> pumpHarness(
        WidgetTester tester, {
        bool short = false,
      }) async {
        h.backend
          ..freeAccessUntil = DateTime.utc(2099)
          ..homeSections = <Map<String, dynamic>>[
            ...ProgramListingFixtures.homeSectionRows(),
            ...ProgramListingFixtures.curatedHomeSectionRows(),
          ]
          ..topicSections = ProgramListingFixtures.topicSectionRows();
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await pump(tester, h.container, short: short);
      }

      void go(String location) => h.container.read(routerProvider).go(location);

      testWidgets('programme map, expanded (p040)', (tester) async {
        await pumpHarness(tester);
        go(programDetailLocation(MockBackend.knownProgramReleaseId));
        await tester.pumpAndSettle();
        await shot('plan_expanded_$l');
      });

      testWidgets('programme map, collapsed (p041)', (tester) async {
        await pumpHarness(tester, short: true);
        go(programDetailLocation(MockBackend.knownProgramReleaseId));
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const Key('program-detail')),
          const Offset(0, -1500),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('plan-toolbar-title')), findsOneWidget);
        await shot('plan_collapsed_$l');
      });

      testWidgets('History (p072)', (tester) async {
        // Three finished free workouts this week, as RP4's golden seeds.
        for (var i = 0; i < 3; i++) {
          final startedAt = now.subtract(Duration(days: i, hours: 2));
          await h.backend.startFreeWorkout(
            clientSessionId: 'dr10b-history-$i',
            workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
            startedAt: startedAt,
          );
          await h.backend.completeWorkout(
            clientSessionId: 'dr10b-history-$i',
            finishedAt: startedAt.add(const Duration(minutes: 17)),
            activeDurationSeconds: 960,
          );
        }
        await pumpHarness(tester);
        go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
        await tester.pumpAndSettle();
        await shot('history_$l');
      });

      Future<void> scrollHomeTo(WidgetTester tester, String key) async {
        final home = find
            .descendant(
              of: find.byKey(const Key('home')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(Key(key)),
          300,
          scrollable: home,
        );
        await tester.pumpAndSettle();
      }

      testWidgets('More list (p081)', (tester) async {
        await pumpHarness(tester);
        await scrollHomeTo(tester, 'home-for-you-more');
        await tester.tap(find.byKey(const Key('home-for-you-more')));
        await tester.pumpAndSettle();
        await shot('more_$l');
      });

      testWidgets('fat-burn topic page (p076)', (tester) async {
        await pumpHarness(tester);
        await scrollHomeTo(tester, 'home-chips');
        final row = find
            .descendant(
              of: find.byKey(const Key('home-chips-row-0')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('home-chip-fatBurn')),
          120,
          scrollable: row,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home-chip-fatBurn')));
        await tester.pumpAndSettle();
        await shot('topic_$l');
      });
    });
  }
}
