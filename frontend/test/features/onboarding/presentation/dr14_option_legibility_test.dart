import 'dart:io';

import 'dart:ui' as ui;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../golden/dr9_content_golden_test.dart' show answerTo;
import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);

  testWidgets('Arabic bundled font: weight axis changes actual ink', (
    tester,
  ) async {
    Future<List<int>> ink(List<ui.FontVariation>? variations) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: const Key('ink'),
            child: ColoredBox(
              color: Colors.white,
              child: Center(
                child: Text(
                  'نشاط معتدل',
                  textDirection: TextDirection.rtl,
                  style: AzmTheme.light().textTheme.titleLarge!.copyWith(
                    color: Colors.black,
                    fontVariations: variations,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('ink')),
      );
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      final bytes = (await tester.runAsync(() => image.toByteData()))!.buffer
          .asUint8List();
      final result = bytes.toList();
      image.dispose();
      return result;
    }

    final implicit = await ink(null);
    final regular = await ink(const [ui.FontVariation('wght', 400)]);
    final bold = await ink(const [ui.FontVariation('wght', 700)]);
    expect(bold, isNot(regular));
    // Preserve the measured result: the existing w700 resolves to real bold
    // ink on this renderer; no production typography override is needed.
    expect(listEquals(implicit, regular), isFalse);
    expect(listEquals(implicit, bold), isTrue);
  });

  for (final language in ['en', 'ar']) {
    for (final width in [360.0, 425.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          '$language $width text $scale: options stay labelled and selectable',
          (tester) async {
            tester.view.physicalSize = Size(width, 944);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final h = WorkoutHarness(backend: MockBackend(onboarded: false));
            addTearDown(h.dispose);
            h.container
                .read(localeControllerProvider.notifier)
                .select(Locale(language));
            await h.container.read(sessionControllerProvider.notifier).signIn();
            const captureKey = Key('capture');
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: h.container,
                child: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 944),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: const RepaintBoundary(
                    key: captureKey,
                    child: AzmApp(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await answerTo(tester, h.container, OnboardingStep.fitnessLevel);
            Future<void> capture(String name) async {
              if (!const bool.fromEnvironment('DR14_OPTION_CAPTURE')) return;
              final boundary = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(captureKey),
              );
              final image = (await tester.runAsync(() => boundary.toImage()))!;
              final bytes = await tester.runAsync(
                () => image.toByteData(format: ui.ImageByteFormat.png),
              );
              final file = File(
                '/tmp/dr14-options/${language}_${width}_${scale}_$name.png',
              );
              file.parent.createSync(recursive: true);
              file.writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            }

            for (final step in [
              OnboardingStep.fitnessLevel,
              OnboardingStep.activityLevel,
              OnboardingStep.weeklyGoal,
            ]) {
              if (step != OnboardingStep.fitnessLevel) {
                h.container
                    .read(onboardingFormControllerProvider.notifier)
                    .goNext();
                await tester.pumpAndSettle();
              }
              final glyphs = tester
                  .widgetList<AzmOptionGlyph>(find.byType(AzmOptionGlyph))
                  .toList();
              expect(
                glyphs.length,
                step == OnboardingStep.fitnessLevel
                    ? 3
                    : step == OnboardingStep.activityLevel
                    ? 4
                    : 2,
              );
              if (step != OnboardingStep.weeklyGoal) {
                for (final glyph in glyphs) {
                  expect(glyph.tinted, isTrue);
                  final ratio =
                      (glyph.discColor.computeLuminance() + 0.05) /
                      (glyph.glyphColor.computeLuminance() + 0.05);
                  expect(
                    ratio,
                    greaterThanOrEqualTo(4.5),
                    reason: 'graphic contrast',
                  );
                }
                final cards = find.byType(OnboardingOptionCard);
                final semantics = tester.ensureSemantics();
                final first = cards.first;
                final labelFinder = find
                    .descendant(of: first, matching: find.byType(Text))
                    .first;
                final text = tester.widget<Text>(labelFinder);
                expect(text.style!.fontSize, 19);
                expect(text.style!.fontWeight, FontWeight.w700);
                expect(
                  Directionality.of(tester.element(first)),
                  language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                );
                if (scale == 1) {
                  expect(
                    tester.getSize(first).height,
                    step == OnboardingStep.fitnessLevel ? 100 : 81,
                  );
                  expect(
                    tester.getTopLeft(cards.at(1)).dy -
                        tester.getTopLeft(first).dy,
                    step == OnboardingStep.fitnessLevel ? 116 : 97,
                  );
                }
                final node = tester.getSemantics(first);
                expect(node.label, contains(text.data!));
                expect(
                  node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
                  isTrue,
                );

                await tester.ensureVisible(first);
                await tester.tap(first);
                await tester.pumpAndSettle();
                expect(
                  tester.widget<OnboardingOptionCard>(first).selected,
                  isTrue,
                );
                expect(
                  tester.getSemantics(first).flagsCollection.isSelected,
                  ui.Tristate.isTrue,
                );
                await capture('${step.name}_selected');
                if (step == OnboardingStep.fitnessLevel) {
                  expect(glyphs.first.icon, Icons.spa_outlined);
                  expect(glyphs.map((g) => g.icon).toSet(), hasLength(3));
                  await tester.ensureVisible(cards.at(1));
                  await tester.tap(cards.at(1));
                  await tester.pumpAndSettle();
                  expect(
                    tester.widget<OnboardingOptionCard>(first).selected,
                    isFalse,
                  );
                }
                semantics.dispose();
              }
              if (step == OnboardingStep.weeklyGoal) {
                expect(glyphs.every((g) => !g.tinted), isTrue);
              }
              expect(tester.takeException(), isNull);
              await capture('${step.name}_unselected');
            }
          },
        );
      }
    }
  }
}
