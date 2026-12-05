import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dr18_home_header.dart';
import '../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    for (final width in AzmGoldenWidth.values) {
      for (final scale in [1.0, 2.0]) {
        for (final count in [0, 1, 12]) {
          testWidgets(
            'B59 ${locale.languageCode} ${width.name} $scale count $count',
            (tester) => exerciseDr18HomeHeader(
              tester,
              locale,
              width,
              scale,
              topInset: 47,
              streakDays: count,
              capture: (phase) async {
                final action = find.byKey(const Key('home-streak'));
                final label = find.byKey(const Key('home-streak-count'));
                final ground = find.byKey(
                  const Key('home-streak-count-ground'),
                );
                final target = tester.getRect(action);
                expect(target.width, greaterThanOrEqualTo(48));
                expect(target.height, greaterThanOrEqualTo(48));
                final tooltip = AppL10n.of(tester.element(action))
                    .rp2bStreakTooltip(count);
                expect(tester.widget<IconButton>(action).tooltip, tooltip);
                final semantics = tester.ensureSemantics();
                try {
                  final node = tester.getSemantics(action);
                  expect(node.flagsCollection.isButton, isTrue);
                  expect(node.tooltip, tooltip);
                } finally {
                  semantics.dispose();
                }
                if (count == 0) {
                  expect(label, findsNothing);
                  expect(ground, findsNothing);
                  return;
                }
                final text = tester.widget<Text>(label);
                expect(text.data, '$count');
                final numeral = tester.getRect(label);
                final background = tester.getRect(ground);
                expect(numeral.center.dx, closeTo(target.center.dx, .01));
                expect(numeral.center.dy, closeTo(target.center.dy + 4.5, .01));
                expect(background.contains(numeral.topLeft), isTrue);
                expect(background.contains(numeral.bottomRight), isTrue);
                expect(target.contains(background.topLeft), isTrue);
                expect(target.contains(background.bottomRight), isTrue);
                final decoration =
                    tester.widget<Container>(ground).decoration!
                        as BoxDecoration;
                final white = text.style!.color!.computeLuminance();
                final red = decoration.color!.computeLuminance();
                expect((white + .05) / (red + .05), closeTo(4.98, .01));
              },
            ),
          );
        }
      }
    }
  }
}
