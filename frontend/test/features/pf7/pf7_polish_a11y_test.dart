import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// PF7: the 200 % text fixes. PF2-F02, the programme-day preview on a
/// 363 dp phone (1080 px at 476 dpi), and PF2-F03, the ruler's tick labels.
/// The test font is wider than Inter or Tajawal, so this is the strict case.
void main() {
  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    final l = locale.languageCode;

    testWidgets('PF2-F02: the programme-day preview at 200 % on a 363 dp '
        'phone does not overflow, top to bottom ($l)', (tester) async {
      final h = WorkoutHarness();
      addTearDown(h.dispose);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 476 / 160;
      addTearDown(tester.view.reset);
      h.container.read(localeControllerProvider.notifier).select(locale);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await h.enroll();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
      h.container
          .read(routerProvider)
          .go(workoutPreviewLocation(Fixture.dayTwo));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('workout-preview-summary')), findsWidgets);
      for (var i = 0; i < 8; i++) {
        await tester.drag(
          find.byKey(const Key('workout-preview')),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'scroll $i');
      }
    });

    for (final (name, sheet) in <(String, Future<void> Function(BuildContext))>[
      (
        'weight',
        (context) => showWeightLogSheet(context, today: DateTime(2026, 10, 29)),
      ),
      ('height', (context) => showHeightSheet(context)),
      (
        'BMI',
        (context) => showBmiSheet(context, today: DateTime(2026, 10, 29)),
      ),
    ]) {
      testWidgets('PF2-F03: the $name ruler labels stay on one line and '
          'apart at 200 % ($l)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: MaterialApp(
              locale: locale,
              theme: AzmTheme.light(locale: locale),
              localizationsDelegates: AppL10n.localizationsDelegates,
              supportedLocales: AppL10n.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: TextButton(
                      onPressed: () => sheet(context),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final rulers = find.byKey(const Key('measure-ruler'));
        expect(rulers, findsWidgets);
        for (final ruler in rulers.evaluate()) {
          final rulerRect = tester.getRect(find.byWidget(ruler.widget));
          final labels = find.descendant(
            of: find.byWidget(ruler.widget),
            matching: find.byKey(const Key('measure-ruler-label')),
          );
          expect(labels, findsWidgets);
          final rects = <Rect>[
            for (final label in labels.evaluate())
              tester.getRect(find.byWidget(label.widget)),
          ]..sort((a, b) => a.left.compareTo(b.left));
          final fontSize = tester.widget<Text>(labels.first).style!.fontSize!;
          for (final rect in rects) {
            // One line at 200 %: no wrap into the ticks below.
            expect(rect.height, lessThan(fontSize * 2 * 1.6));
            expect(rect.top, greaterThanOrEqualTo(rulerRect.top - 0.5));
          }
          for (var i = 1; i < rects.length; i++) {
            expect(
              rects[i].left,
              greaterThanOrEqualTo(rects[i - 1].right),
              reason: 'labels ${i - 1} and $i overlap',
            );
          }
        }
      });
    }
  }
}
