import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

/// UX1 (accessibility): at 200 % text on a 360 dp phone the workout
/// summary's "Plan progress" title and its week/day label wrap instead of
/// being cut with an ellipsis (`_SummaryPlanProgressCard`), in English LTR
/// and Arabic RTL.
void main() {
  // The real bundled metrics (Noto Naskh Arabic/Outfit since RP1), as on a
  // phone: the default test font's
  // square glyphs are wider and would wrap even at 100 %.
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  /// Fails when [finder]'s paragraph was ellipsized or clipped: the text
  /// laid out in full, inside its own box.
  void expectNotTruncated(WidgetTester tester, Finder finder, String what) {
    expect(finder, findsOneWidget, reason: what);
    final paragraph = tester.renderObject<RenderParagraph>(finder);
    expect(paragraph.didExceedMaxLines, isFalse, reason: '$what is cut');
    final full = paragraph.getMaxIntrinsicWidth(double.infinity);
    final lines = paragraph
        .getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: paragraph.text.toPlainText().length,
          ),
        )
        .length;
    expect(
      paragraph.size.width >= full - 0.5 || lines > 1,
      isTrue,
      reason: '$what neither fits on one line nor wraps',
    );
  }

  Future<void> openSummary(
    WidgetTester tester,
    Locale locale,
    double textScale,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    final enrollment = await h.enroll();
    await h.controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      release: await h.release(
        MockBackend.workoutReleaseOneId,
        locale: locale.languageCode,
      ),
      contentLocale: locale.languageCode,
    );
    // Day one is a single 60 s timed set: it completes the workout.
    for (var i = 0; i < 60; i++) {
      h.tick();
    }
    await h.settle();

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();
  }

  for (final (locale, title, day) in <(Locale, String, String)>[
    (AzmLocales.english, 'Plan progress', 'Week 1 · Day 1'),
    (AzmLocales.arabic, 'تقدم الخطة', 'الأسبوع 1 · اليوم 1'),
  ]) {
    testWidgets('at 200 % the plan-progress title and day label wrap, never '
        'truncate (${locale.languageCode})', (tester) async {
      await openSummary(tester, locale, 2.0);

      final titleFinder = find.text(title);
      await tester.scrollUntilVisible(titleFinder, 200);
      await tester.pumpAndSettle();
      expect(
        MediaQuery.textScalerOf(tester.element(titleFinder)).scale(10),
        20,
      );
      expectNotTruncated(tester, titleFinder, 'the title');
      expectNotTruncated(tester, find.text(day), 'the week/day label');
      h.dispose();
    });

    testWidgets('at 100 % the title and day label share a line, the label at '
        'the end (${locale.languageCode})', (tester) async {
      await openSummary(tester, locale, 1.0);
      final titleFinder = find.text(title);
      await tester.scrollUntilVisible(titleFinder, 200);
      await tester.pumpAndSettle();
      final dayFinder = find.text(day);
      final bar = find.byType(LinearProgressIndicator);
      expect(
        tester.getCenter(dayFinder).dy,
        closeTo(tester.getCenter(titleFinder).dy, 2),
      );
      if (locale == AzmLocales.english) {
        expect(
          tester.getTopRight(dayFinder).dx,
          closeTo(tester.getTopRight(bar).dx, 1),
        );
      } else {
        expect(
          tester.getTopLeft(dayFinder).dx,
          closeTo(tester.getTopLeft(bar).dx, 1),
        );
      }
      expectNotTruncated(tester, titleFinder, 'the title');
      h.dispose();
    });
  }
}
