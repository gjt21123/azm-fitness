import 'dart:async';
import 'dart:math' as math;

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/workout/presentation/next_workout_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/golden_harness.dart';

// Geometry only, with bundled fonts. PNG baselines stay coordinator-owned.
// Original XML positions use the 1264×2736 canvas at density 476. Allow two
// physical pixels for fractional dp/425-width rounding and hairline placement.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final language in <String>['ar', 'en']) {
    for (final twentyFour in <bool>[false, true]) {
      for (final width in AzmGoldenWidth.values) {
        testWidgets('p106 XML layout $language 24h=$twentyFour ${width.name}', (
          tester,
        ) async {
          useAzmGoldenWidth(tester, width);
          final locale = Locale(language);
          await tester.pumpWidget(
            MaterialApp(
              theme: AzmTheme.light(locale: locale),
              locale: locale,
              localizationsDelegates: AppL10n.localizationsDelegates,
              supportedLocales: AppL10n.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(alwaysUse24HourFormat: twentyFour),
                child: child!,
              ),
              home: const Scaffold(),
            ),
          );
          await tester.pumpAndSettle();
          final context = tester.element(find.byType(Scaffold));
          unawaited(showNextWorkoutSheet(context));
          await tester.pumpAndSettle();
          final dpr = tester.view.devicePixelRatio;
          final size = tester.view.physicalSize / dpr;
          final factor = math.min(1.0, size.width / 425);
          double capture(double pixels) => pixels * 160 / 476 * factor;
          double y(double originalY) => size.height - capture(2736 - originalY);
          final tolerance = 2 / dpr;
          Rect rect(String key) => tester.getRect(find.byKey(Key(key)));
          final sheet = rect('next-workout-sheet');
          final title = rect('next-workout-title-slot');
          final hour = rect('next-workout-hour');
          final rulesFinder = find.descendant(
            of: find.byKey(const Key('next-workout-hour')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container && widget.decoration is BoxDecoration,
            ),
          );
          final rulesRect = tester.getRect(rulesFinder);
          final border =
              (tester.widget<Container>(rulesFinder).decoration!
                          as BoxDecoration)
                      .border!
                  as Border;
          final topRule = rulesRect.top + border.top.width / 2;
          final bottomRule = rulesRect.bottom - border.bottom.width / 2;
          final divider = rect('next-workout-divider');
          final done = rect('next-workout-done');
          final optOut = rect('next-workout-no-reminder');
          // Text may wrap and grow the header on a narrow translated layout.
          final extraHeader = math.max(
            0.0,
            title.height - math.max(48, capture(119)),
          );
          expect(sheet.top, closeTo(y(1183) - extraHeader, tolerance));
          if (width == AzmGoldenWidth.capture) {
            expect(title.top, closeTo(y(1246), tolerance));
            expect(title.bottom, closeTo(y(1365), tolerance));
          }
          expect(hour.top, closeTo(y(1428), tolerance));
          expect(hour.bottom, closeTo(y(2254), tolerance));
          expect(hour.center.dy, closeTo(y(1841), tolerance));
          expect((topRule + bottomRule) / 2, closeTo(y(1841), tolerance));
          expect(divider.top, closeTo(y(2317), tolerance));
          expect(divider.bottom, closeTo(y(2318), tolerance));
          expect(done.top, closeTo(y(2350), tolerance));
          expect(done.height, closeTo(math.max(48, capture(159)), tolerance));
          expect(done.left, closeTo(capture(51), tolerance));
          expect(done.right, closeTo(size.width - capture(51), tolerance));
          expect(optOut.height, greaterThanOrEqualTo(48));
          expect(
            optOut.top,
            closeTo(y(2522) + math.max(0, 48 - capture(159)), tolerance),
          );
          expect(sheet.bottom, closeTo(size.height, tolerance));
          expect(
            tester
                .getSize(find.byKey(const Key('next-workout-info')))
                .shortestSide,
            greaterThanOrEqualTo(48),
          );
          expect(tester.takeException(), isNull);
          debugPrint(
            'p106 $language 24h=$twentyFour ${width.name}: physical sheetTop=${sheet.top * dpr}, titleTop=${title.top * dpr}, pickerCenter=${hour.center.dy * dpr}, blueRuleCenters=${topRule * dpr}/${bottomRule * dpr}, dividerTop=${divider.top * dpr}, DoneTop=${done.top * dpr}; tolerance=2 physical px',
          );
        });
      }
    }
  }

  for (final language in <String>['ar', 'en']) {
    for (final twentyFour in <bool>[false, true]) {
      testWidgets('p106 bundled large text scrolls $language 24h=$twentyFour', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1080, 1200);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final locale = Locale(language);
        await tester.pumpWidget(
          MaterialApp(
            theme: AzmTheme.light(locale: locale),
            locale: locale,
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: twentyFour,
                textScaler: const TextScaler.linear(2),
                padding: const EdgeInsets.only(bottom: 24),
              ),
              child: child!,
            ),
            home: const Scaffold(),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(Scaffold));
        final l10n = AppL10n.of(context);
        unawaited(showNextWorkoutSheet(context));
        await tester.pumpAndSettle();
        final info = find.byKey(const Key('next-workout-info'));
        await tester.ensureVisible(info);
        await tester.tap(info);
        await tester.pumpAndSettle();
        expect(find.text(l10n.rp3bNextNote), findsOneWidget);
        await tester.tap(
          find.text(MaterialLocalizations.of(context).closeButtonLabel),
        );
        await tester.pumpAndSettle();
        final hour = find.byKey(const Key('next-workout-hour'));
        await tester.ensureVisible(hour);
        await tester.pumpAndSettle();
        expect(tester.getRect(hour).center.dy, inInclusiveRange(0, 400));
        expect(
          find.byKey(const Key('next-workout-period')),
          twentyFour ? findsNothing : findsOneWidget,
        );
        final done = find.byKey(const Key('next-workout-done'));
        await tester.ensureVisible(done);
        await tester.pumpAndSettle();
        expect(tester.getRect(done).center.dy, inInclusiveRange(0, 400));
        expect(tester.getSize(done).height, greaterThanOrEqualTo(48));
        final optOut = find.byKey(const Key('next-workout-no-reminder'));
        await tester.ensureVisible(optOut);
        await tester.tap(optOut);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('next-workout-sheet')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final bottom in <double>[20, 50]) {
    testWidgets('p106 bottom safe inset $bottom is included once', (
      tester,
    ) async {
      useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
      await tester.pumpWidget(
        MaterialApp(
          theme: AzmTheme.light(locale: const Locale('en')),
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: EdgeInsets.only(bottom: bottom)),
            child: child!,
          ),
          home: const Scaffold(),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(showNextWorkoutSheet(tester.element(find.byType(Scaffold))));
      await tester.pumpAndSettle();
      final dpr = tester.view.devicePixelRatio;
      final size = tester.view.physicalSize / dpr;
      final factor = math.min(1.0, size.width / 425);
      double capture(double pixels) => pixels * 160 / 476 * factor;
      final footerReserve = capture(79) - (48 - capture(135));
      final excess = math.max(0.0, bottom - footerReserve);
      final done = tester.getRect(find.byKey(const Key('next-workout-done')));
      expect(
        done.top,
        closeTo(size.height - capture(2736 - 2350) - excess, 2 / dpr),
      );
      final optOut = tester.getRect(
        find.byKey(const Key('next-workout-no-reminder')),
      );
      expect(
        size.height - optOut.bottom,
        greaterThanOrEqualTo(bottom - 2 / dpr),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
