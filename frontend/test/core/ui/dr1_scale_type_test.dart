import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_palette.dart';
import 'package:azm_app/app/theme/azm_scale.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/ui/azm_bottom_sheet.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/core/ui/azm_controls.dart';
import 'package:azm_app/core/ui/azm_tab_page_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR1 (D-060 Q2, Q3; PAR2 X2, X3, X5, X7): the width rule, the type
/// foundation, the select pill, the compact switch, the thin slider and the
/// solid sheet confirm. UI_CONTRACT.md "DR1: scale and type foundation".
void main() {
  Widget host(
    Widget child, {
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
    double width = 425,
  }) {
    final theme = brightness == Brightness.light
        ? AzmTheme.light(locale: locale)
        : AzmTheme.dark(locale: locale);
    return MediaQuery(
      data: MediaQueryData(size: Size(width, 900)),
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        theme: theme,
        builder: (context, child) => AzmScriptTheme(child: child!),
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('AzmScale, the width rule', () {
    test('is 1 at the capture width and above, never larger', () {
      expect(AzmScale.forWidth(425).factor, 1);
      expect(AzmScale.forWidth(480).factor, 1);
      expect(AzmScale.forWidth(900).dp(91), 91);
    });

    test('shrinks by width / 425 below it', () {
      expect(AzmScale.forWidth(360).factor, closeTo(360 / 425, 1e-9));
      expect(AzmScale.forWidth(360).dp(318), closeTo(269.36, 0.01));
      expect(AzmScale.forWidth(412).dp(91), closeTo(88.22, 0.01));
    });

    test('keeps a floor, so a hit area never goes below 48', () {
      expect(
        AzmScale.forWidth(320).dp(52, floor: AzmScale.minTapTarget),
        AzmScale.minTapTarget,
      );
    });

    test('a zero or missing width is treated as unscaled', () {
      expect(AzmScale.forWidth(0).factor, 1);
      expect(AzmScale.forWidth(double.nan).factor, 1);
    });

    testWidgets('reads the screen width from the context', (tester) async {
      late double narrow;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              narrow = context.azmDp(318);
              return const SizedBox();
            },
          ),
          width: 360,
        ),
      );
      expect(narrow, closeTo(269.36, 0.01));
    });
  });

  group('type', () {
    for (final locale in const <Locale>[Locale('ar'), Locale('en')]) {
      testWidgets('a tab title is 21 bold (${locale.languageCode})', (
        tester,
      ) async {
        await tester.pumpWidget(
          host(const AzmTabPageHeader(title: 'DISCOVER'), locale: locale),
        );
        final text = tester.widget<Text>(find.text('DISCOVER'));
        expect(text.style?.fontSize, AzmTokens.textSizeTabTitle);
        expect(text.style?.fontSize, 21);
        expect(text.style?.fontWeight, FontWeight.w700);
      });
    }

    testWidgets('a theme sheet title is 21 bold', (tester) async {
      await tester.pumpWidget(
        host(
          const AzmBottomSheetScaffold(
            title: 'Weight',
            children: <Widget>[SizedBox(height: 10)],
          ),
        ),
      );
      final text = tester.widget<Text>(find.text('Weight'));
      expect(text.style?.fontSize, 21);
      expect(text.style?.fontWeight, FontWeight.w700);
    });
  });

  group('AzmSelectPill', () {
    for (final brightness in Brightness.values) {
      testWidgets('drawn 32 dp in a 48 dp hit area, ${brightness.name}', (
        tester,
      ) async {
        var taps = 0;
        await tester.pumpWidget(
          host(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AzmSelectPill(
                  label: 'Abs',
                  selected: true,
                  onTap: () => taps++,
                ),
                AzmSelectPill(label: 'Arm', selected: false, onTap: () {}),
              ],
            ),
            brightness: brightness,
          ),
        );
        final selected = find.widgetWithText(AzmSelectPill, 'Abs');
        expect(tester.getSize(selected).height, 48);
        final drawn = tester.getSize(
          find
              .descendant(of: selected, matching: find.byType(DecoratedBox))
              .first,
        );
        expect(drawn.height, AzmTokens.selectPillHeight);
        await tester.tap(selected);
        expect(taps, 1);
        expect(
          tester.getSemantics(selected),
          isSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label: 'Abs',
          ),
        );
        // The selected pill has the 1 dp accent edge; the other none.
        ShapeBorder shapeOf(String label) =>
            (tester
                        .widget<DecoratedBox>(
                          find
                              .descendant(
                                of: find.widgetWithText(AzmSelectPill, label),
                                matching: find.byType(DecoratedBox),
                              )
                              .first,
                        )
                        .decoration
                    as ShapeDecoration)
                .shape;
        expect(
          (shapeOf('Abs') as StadiumBorder).side.width,
          AzmTokens.selectPillOutline,
        );
        expect((shapeOf('Arm') as StadiumBorder).side, BorderSide.none);
      });
    }
  });

  group('AzmSwitch', () {
    testWidgets('is the compact switch in a 48 dp hit area', (tester) async {
      var value = false;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => AzmSwitch(
              switchKey: const Key('s'),
              value: value,
              onChanged: (next) => setState(() => value = next),
            ),
          ),
        ),
      );
      final size = tester.getSize(find.byKey(const Key('s')));
      // Material 2 geometry: 59 × 48 with the padded target, against
      // Material 3's 60 × 48 around a 52 × 32 track.
      expect(size.height, 48);
      final inner = tester.element(find.byKey(const Key('s')));
      expect(Theme.of(inner).useMaterial3, isFalse);
      await tester.tap(find.byKey(const Key('s')));
      await tester.pump();
      expect(value, isTrue);
      expect(
        tester.getSemantics(find.byKey(const Key('s'))),
        isSemantics(
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
    });

    test('on is a blue thumb over the blue at 50 %', () {
      final theme = AzmTheme.light();
      final on = <WidgetState>{WidgetState.selected};
      expect(
        theme.switchTheme.thumbColor?.resolve(on),
        AzmReferencePalette.primary,
      );
      expect(
        theme.switchTheme.trackColor?.resolve(on),
        AzmReferencePalette.primary.withValues(alpha: 0.5),
      );
    });
  });

  test('the slider is a 2 dp track with a 5 dp-radius thumb', () {
    final slider = AzmTheme.light().sliderTheme;
    expect(slider.trackHeight, AzmTokens.sliderTrackHeight);
    expect(
      (slider.thumbShape! as RoundSliderThumbShape).enabledThumbRadius,
      AzmTokens.sliderThumbRadius,
    );
  });

  group('the gradient and the sheet confirm (D-060 Q3)', () {
    test('the gradient starts at the bluer #389AEB, 3:1 under white', () {
      expect(AzmReferencePalette.primaryGradientStart, const Color(0xFF389AEB));
      final ratio =
          (1.05) /
          (AzmReferencePalette.primaryGradientStart.computeLuminance() + 0.05);
      expect(ratio, greaterThanOrEqualTo(3.0));
    });

    testWidgets('solid paints the blue, not the gradient', (tester) async {
      await tester.pumpWidget(
        host(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AzmPrimaryButton(
                key: Key('solid'),
                label: 'Done',
                onPressed: _noop,
                solid: true,
              ),
              AzmPrimaryButton(
                key: Key('gradient'),
                label: 'Start',
                onPressed: _noop,
              ),
            ],
          ),
        ),
      );
      ShapeDecoration decorationOf(String key) =>
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byKey(Key(key)),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      expect(decorationOf('solid').color, AzmTokens.action);
      expect(decorationOf('solid').gradient, isNull);
      expect(decorationOf('gradient').gradient, AzmTokens.primaryGradient);
    });
  });
}

void _noop() {}
