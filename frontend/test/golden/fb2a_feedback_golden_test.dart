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

/// FB2a goldens, Arabic RTL and English LTR at 100 % and 200 % text scale:
/// RFC-0004 §D.1 "How did that feel?" answered on the result screen, the
/// §D.2 quit-reason sheet, and the *pain* safety copy.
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

      testWidgets('how did that feel, answered ($label, $scaleLabel%)', (
        tester,
      ) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        await h.reviewPromptStore.markAsked();
        h.container.read(localeControllerProvider.notifier).select(locale);
        await startDayOne(h, label);
        for (var i = 0; i < 60; i++) {
          h.tick();
        }
        await h.settle();
        await h.controller.rateFeel(SessionFeel.tooHard);
        await h.settle();

        await pumpAt(tester, h, scale);
        h.container.read(routerProvider).go(workoutSummaryLocation);
        await tester.pumpAndSettle();
        final card = find.byKey(const Key('feedback-feel'));
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('workout-summary')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await expectLater(
          card,
          matchesGoldenFile('goldens/fb2a_feel_${label}_$scaleLabel.png'),
        );
      });

      testWidgets('quit-reason sheet ($label, $scaleLabel%)', (tester) async {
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
        expect(find.byKey(const Key('feedback-quit-sheet')), findsOneWidget);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/fb2a_quit_${label}_$scaleLabel.png'),
        );

        if (scale == 1.0) {
          // DR8: pain is behind "More" (three reasons first).
          await tester.tap(find.byKey(const Key('feedback-quit-more')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('feedback-quit-pain')));
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/fb2a_pain_$label.png'),
          );
          expect(h.backend.feedbackWrites, isEmpty);
        }
        // Leave the workout running state cleanly: the sheet closes as skip.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        h.dispose();
      });
    }
  }
}
