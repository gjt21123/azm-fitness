import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// FB2c goldens, Arabic RTL and English LTR at 100 % and 200 % text scale:
/// RFC-0004 §D.2's follow-ups of the quit sheet — "Make the plan easier?"
/// on the summary after *too hard*, the same offer below the *pain* safety
/// copy, and the *don't know how* instructions hint.
void main() {
  setUpAll(loadAzmGoldenFonts);

  Future<void> pumpAt(
    WidgetTester tester,
    WorkoutHarness h,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        // From the view, so a modal sheet knows the screen it sits on.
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

  Future<void> startDayOne(WorkoutHarness h, String locale) async {
    final enrollment = await h.enroll();
    await h.controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      release: await h.release(MockBackend.workoutReleaseOneId),
      contentLocale: locale,
    );
    await h.settle();
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final label = locale.languageCode;

      for (final reason in <SessionQuitReason>[
        SessionQuitReason.tooHard,
        SessionQuitReason.dontKnowHow,
      ]) {
        final name = reason == SessionQuitReason.tooHard
            ? 'too_hard_offer'
            : 'dont_know_how_hint';
        testWidgets('summary after ${reason.wireName} ($label, $scaleLabel%)', (
          tester,
        ) async {
          final h = WorkoutHarness();
          addTearDown(h.dispose);
          await h.reviewPromptStore.markAsked();
          h.container.read(localeControllerProvider.notifier).select(locale);
          await startDayOne(h, label);
          h.tick();
          await h.controller.abandon(quitReason: reason);
          await h.settle();

          await pumpAt(tester, h, scale);
          h.container.read(routerProvider).go(workoutSummaryLocation);
          await tester.pumpAndSettle();
          final target = find.byKey(
            Key(
              reason == SessionQuitReason.tooHard
                  ? 'fb2c-easier-offer'
                  : 'feedback-quit-dont-know-how-hint',
            ),
          );
          await tester.scrollUntilVisible(
            target,
            200,
            scrollable: find
                .descendant(
                  of: find.byKey(const Key('workout-summary')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await expectLater(
            target,
            matchesGoldenFile('goldens/fb2c_${name}_${label}_$scaleLabel.png'),
          );
        });
      }

      testWidgets('pain safety copy with the offer ($label, $scaleLabel%)', (
        tester,
      ) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        h.container.read(localeControllerProvider.notifier).select(locale);
        await startDayOne(h, label);
        await pumpAt(tester, h, scale);
        h.container.read(routerProvider).go(workoutPlayerLocation);
        await tester.pumpAndSettle();
        // RP3 (d127): Back opens the blue quit overlay directly.
        await tester.tap(find.byKey(const Key('player-abandon')));
        await tester.pumpAndSettle();
        // RP3b (p102): the light overlay first (it scrolls at 200 %).
        await tester.ensureVisible(find.byKey(const Key('quit-later')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('quit-later')));
        await tester.pumpAndSettle();
        // DR8: pain is behind "More" (three reasons first).
        await tester.ensureVisible(find.byKey(const Key('feedback-quit-more')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('feedback-quit-more')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('feedback-quit-pain')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('feedback-quit-pain')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('fb2c-pain-easier')), findsOneWidget);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/fb2c_pain_offer_${label}_$scaleLabel.png'),
        );
        expect(h.backend.feedbackWrites, isEmpty);
        // Close the sheet as "End workout": nothing is sent.
        await tester.ensureVisible(
          find.byKey(const Key('feedback-quit-pain-ok')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('feedback-quit-pain-ok')));
        await tester.pumpAndSettle();
        h.dispose();
      });
    }
  }
}
