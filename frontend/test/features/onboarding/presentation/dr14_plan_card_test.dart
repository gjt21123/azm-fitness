import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/backend/program_listing_row.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/application/personal_plan.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/content_backed.dart';
import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';
import '../../../golden/dr9_content_golden_test.dart' show answerTo;

void main() {
  setUpAll(loadAzmGoldenFonts);
  final content = AzmContent.load();
  for (final language in ['en', 'ar']) {
    for (final width in [360.0, 425.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          '$language $width text $scale: real plan details and START',
          (tester) async {
            tester.view.physicalSize = Size(width, 944);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final h = WorkoutHarness(
              backend: ContentMockBackend(content, onboarded: false),
            );
            addTearDown(h.dispose);
            h.container
                .read(localeControllerProvider.notifier)
                .select(Locale(language));
            await h.container.read(sessionControllerProvider.notifier).signIn();
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: h.container,
                child: MaterialApp(
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, 944),
                      textScaler: const TextScaler.linear(1),
                    ),
                    child: const AzmApp(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await answerTo(tester, h.container, OnboardingStep.planReady);
            await tester.pumpAndSettle();
            // Apply large text only after reaching the owned plan screen.
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: h.container,
                child: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 944),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: const AzmApp(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final bodyFinder = find.byKey(
              const Key('onboarding-plan-card-body'),
            );
            final body = tester.widget<Text>(bodyFinder);
            expect(
              MediaQuery.textScalerOf(tester.element(bodyFinder)).scale(10),
              scale * 10,
            );
            expect(body.maxLines, 4);
            expect(body.data!.length, greaterThan(150));
            expect(
              tester
                  .widget<Text>(
                    find.byKey(const Key('onboarding-plan-card-title')),
                  )
                  .overflow,
              isNot(TextOverflow.ellipsis),
            );
            final start = find.byKey(const Key('onboarding-continue'));
            expect(start.hitTestable(), findsOneWidget);
            final details = find.byKey(const Key('onboarding-plan-details'));
            await tester.ensureVisible(details);
            await tester.pumpAndSettle();
            expect(details.hitTestable(), findsOneWidget);
            if (const bool.fromEnvironment('DR14_CAPTURE')) {
              await expectLater(
                find.byType(AzmApp),
                matchesGoldenFile(
                  '/workspace/dr14_${language}_${width}_$scale.png',
                ),
              );
            }
            final reason = AppL10n.of(tester.element(details))
                .planMixedFocusReason;
            expect(find.text(reason), findsNothing);
            await tester.tap(details);
            await tester.pumpAndSettle();
            expect(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text(body.data!),
              ),
              findsOneWidget,
            );
            final explained = find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text(reason),
            );
            expect(explained, findsOneWidget);
            await tester.ensureVisible(explained);
            await tester.pumpAndSettle();
            expect(explained.hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
            await tester.tap(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byIcon(Icons.close),
              ),
            );
            await tester.pumpAndSettle();
            expect(start.hitTestable(), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
    for (final missingTemplates in [false, true]) {
      testWidgets(
        '$language exact and fallback focus rationale exclusions (missing templates: $missingTemplates)',
        (tester) async {
          final h = WorkoutHarness(
            backend: missingTemplates
                ? _OnlyChallenges(content)
                : ContentMockBackend(content, onboarded: false),
          );
          addTearDown(h.dispose);
          h.container
              .read(localeControllerProvider.notifier)
              .select(Locale(language));
          await h.container.read(sessionControllerProvider.notifier).signIn();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: h.container,
              child: const AzmApp(),
            ),
          );
          await tester.pumpAndSettle();
          await answerTo(tester, h.container, OnboardingStep.planReady);
          final form = h.container.read(
            onboardingFormControllerProvider.notifier,
          );
          for (final areas
              in missingTemplates
                  ? [
                      [AzmFocusArea.arm, AzmFocusArea.abs],
                    ]
                  : [
                      <AzmFocusArea>[],
                      [AzmFocusArea.fullBody],
                      [AzmFocusArea.arm, AzmFocusArea.chest],
                    ]) {
            for (final area
                in h.container
                    .read(onboardingFormControllerProvider)
                    .focusAreas
                    .toList()) {
              form.toggleFocusArea(area);
            }
            for (final area in areas) {
              form.toggleFocusArea(area);
            }
            await tester.pumpAndSettle();
            final inputs = OnboardingPlanInputs.of(
              h.container.read(onboardingFormControllerProvider),
            );
            final actual = await h.container.read(
              onboardingPlanSuggestionProvider(inputs).future,
            );
            expect(
              actual!.match.step,
              missingTemplates
                  ? PersonalPlanMatchStep.challenge
                  : PersonalPlanMatchStep.exact,
            );
            final details = find.byKey(const Key('onboarding-plan-details'));
            final l10n = AppL10n.of(tester.element(details));
            await tester.ensureVisible(details);
            await tester.pumpAndSettle();
            await tester.tap(details);
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsOneWidget);
            expect(
              find.text(actual.release.translations.first.description!),
              findsWidgets,
            );
            expect(find.text(l10n.planMixedFocusReason), findsNothing);
            await tester.tap(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byIcon(Icons.close),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}

class _OnlyChallenges extends ContentMockBackend {
  _OnlyChallenges(super.content) : super(onboarded: false);

  @override
  Future<List<ProgramListingRow>> fetchProgramListingRows() async =>
      (await super.fetchProgramListingRows())
          .where((row) => row.personalFocus == null)
          .toList();
}
