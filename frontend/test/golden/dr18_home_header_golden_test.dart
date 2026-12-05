import 'dart:math' as math;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr18_home_header.dart';
import '../support/golden_harness.dart';

/// Windows owns baseline generation. Each pair follows one actual Home drag.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    for (final count in [1, 12]) {
      for (final scale in [1.0, 2.0]) {
        final name = '${locale.languageCode}_${count}_${(scale * 100).round()}';
        testWidgets('DR18 counted flame $name', (tester) async {
          await exerciseDr18HomeHeader(
            tester,
            locale,
            AzmGoldenWidth.capture,
            scale,
            streakDays: count,
            capture: (phase) async {
              if (phase != 'before') return;
              final target = find.byKey(const Key('home-streak'));
              final label = find.byKey(const Key('home-streak-count'));
              final ground = find.byKey(const Key('home-streak-count-ground'));
              final targetRect = tester.getRect(target);
              final textRect = tester.getRect(label);
              final backgroundRect = tester.getRect(ground);
              expect(textRect.center.dx, closeTo(targetRect.center.dx, .01));
              expect(
                textRect.center.dy,
                closeTo(targetRect.center.dy + 4.5, .01),
              );
              expect(backgroundRect.contains(textRect.topLeft), isTrue);
              expect(backgroundRect.contains(textRect.bottomRight), isTrue);
              expect(targetRect.contains(backgroundRect.topLeft), isTrue);
              expect(targetRect.contains(backgroundRect.bottomRight), isTrue);
              final text = tester.widget<Text>(label);
              expect(text.data, '$count');
              final decoration =
                  tester.widget<Container>(ground).decoration! as BoxDecoration;
              final fg = text.style!.color!.computeLuminance();
              final bg = decoration.color!.computeLuminance();
              expect(
                (math.max(fg, bg) + .05) / (math.min(fg, bg) + .05),
                greaterThanOrEqualTo(4.5),
              );
              final handle = tester.ensureSemantics();
              try {
                final button = tester.getSemantics(target);
                expect(button.flagsCollection.isButton, isTrue);
                expect(
                  button.tooltip,
                  AppL10n.of(tester.element(target)).rp2bStreakTooltip(count),
                );
              } finally {
                handle.dispose();
              }

              // Only the clickable control belongs to this comparison.
              final box = tester.renderObject<RenderBox>(target);
              RenderObject boundary = box;
              while (!boundary.isRepaintBoundary) {
                boundary = boundary.parent!;
              }
              final bounds = MatrixUtils.transformRect(
                box.getTransformTo(boundary),
                Offset.zero & box.size,
              );
              final layer = boundary.debugLayer! as OffsetLayer;
              final image = (await tester.runAsync(
                () => layer.toImage(
                  bounds,
                  pixelRatio: tester.view.devicePixelRatio,
                ),
              ))!;
              try {
                await expectLater(
                  image,
                  matchesGoldenFile('goldens/dr18_counted_flame_$name.png'),
                );
              } finally {
                image.dispose();
              }
            },
          );
        });
      }
    }
  }
  for (final locale in AzmLocales.supported) {
    testWidgets('DR18 ${locale.languageCode} inset scroll pair', (
      tester,
    ) async {
      await exerciseDr18HomeHeader(
        tester,
        locale,
        AzmGoldenWidth.capture,
        1,
        topInset: 47,
        capture: (phase) => expectLater(
          find.byType(AzmApp),
          matchesGoldenFile(
            'goldens/dr18_home_header_${locale.languageCode}_capture_100_inset47_$phase.png',
          ),
        ),
      );
    });
  }
  for (final locale in AzmLocales.supported) {
    for (final width in AzmGoldenWidth.values) {
      for (final scale in <double>[1, 2]) {
        final name =
            '${locale.languageCode}_${width.name}_${(scale * 100).round()}';
        testWidgets('DR18 Home scroll pair $name', (tester) async {
          await exerciseDr18HomeHeader(
            tester,
            locale,
            width,
            scale,
            capture: (phase) => expectLater(
              find.byType(AzmApp),
              matchesGoldenFile('goldens/dr18_home_header_${name}_$phase.png'),
            ),
          );
        });
      }
    }
  }
}
