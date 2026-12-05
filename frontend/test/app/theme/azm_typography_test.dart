import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// DS1 (D-031): one type scale inside `ThemeData`, with the script's own
/// family as the primary family and no Arabic fallback. RP1 (D-043): the
/// Arabic family borrows only Latin letters, digits and punctuation from
/// Outfit; the
/// scale is the design reference's, measured in UI_CONTRACT.md
/// "Reference-parity tokens and components"; the families are Noto Naskh
/// Arabic and Outfit.
final Set<double> _scale = <double>{
  56,
  44,
  30,
  28,
  24,
  22,
  21,
  19,
  17,
  16,
  15,
  14,
  13,
};

Map<String, TextStyle> _roles(TextTheme t) => <String, TextStyle>{
  'displayLarge': t.displayLarge!,
  'displayMedium': t.displayMedium!,
  'displaySmall': t.displaySmall!,
  'headlineLarge': t.headlineLarge!,
  'headlineMedium': t.headlineMedium!,
  'headlineSmall': t.headlineSmall!,
  'titleLarge': t.titleLarge!,
  'titleMedium': t.titleMedium!,
  'titleSmall': t.titleSmall!,
  'bodyLarge': t.bodyLarge!,
  'bodyMedium': t.bodyMedium!,
  'bodySmall': t.bodySmall!,
  'labelLarge': t.labelLarge!,
  'labelMedium': t.labelMedium!,
  'labelSmall': t.labelSmall!,
};

void main() {
  test('every textSize token is a step of the reference scale', () {
    const tokens = <double>[
      AzmTokens.textSizeDisplay,
      AzmTokens.textSizeDisplayMedium,
      AzmTokens.textSizeDisplaySmall,
      AzmTokens.textSizeExerciseName,
      AzmTokens.textSizeDialogTitle,
      AzmTokens.textSizeCardTitle,
      AzmTokens.textSizeH1,
      AzmTokens.textSizeH2,
      AzmTokens.textSizeH3,
      AzmTokens.textSizeH4,
      AzmTokens.textSizeOption,
      AzmTokens.textSizeButton,
      AzmTokens.textSizeBody,
      AzmTokens.textSizeRowTitle,
      AzmTokens.textSizeLabel,
      AzmTokens.textSizeCaption,
      AzmTokens.textSizeNavLabel,
      AzmTokens.textSizeTag,
      AzmTokens.textSizeHelper,
    ];
    expect(tokens.toSet(), _scale);
    expect(tokens.reduce((a, b) => a < b ? a : b), 13, reason: 'Arabic floor');
  });

  for (final brightness in Brightness.values) {
    test('Arabic $brightness theme: Noto Naskh Arabic is primary, Outfit only '
        'for Latin and digits', () {
      final theme = brightness == Brightness.light
          ? AzmTheme.light()
          : AzmTheme.dark();
      for (final MapEntry(key: role, value: style) in _roles(
        theme.textTheme,
      ).entries) {
        expect(_scale, contains(style.fontSize), reason: role);
        if (role.startsWith('display')) {
          // Figures: Outfit with tabular digits in both scripts.
          expect(style.fontFamily, AzmTokens.latinFamily, reason: role);
          expect(
            style.fontFeatures,
            contains(const FontFeature.tabularFigures()),
            reason: role,
          );
        } else {
          // Arabic glyphs come from the primary family. The bundled Naskh
          // has no Latin letters, digits or ASCII punctuation
          // (`assets/fonts/FONTS.md`), so only those reach the fallback.
          expect(style.fontFamily, AzmTokens.arabicFamily, reason: role);
          expect(style.fontFamilyFallback, const <String>[
            AzmTokens.latinFamily,
          ], reason: role);
        }
      }
    });
  }

  test('English theme: Outfit is primary', () {
    final theme = AzmTheme.light(locale: const Locale('en'));
    for (final MapEntry(key: role, value: style) in _roles(
      theme.textTheme,
    ).entries) {
      expect(style.fontFamily, AzmTokens.latinFamily, reason: role);
      expect(_scale, contains(style.fontSize), reason: role);
    }
  });

  for (final (locale, family) in <(Locale, String)>[
    (const Locale('ar'), AzmTokens.arabicFamily),
    (const Locale('en'), AzmTokens.latinFamily),
  ]) {
    testWidgets('AzmScriptTheme gives ${locale.languageCode} text $family', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // Deliberately the Arabic default, as `AzmApp` passes it: the
          // builder must swap the family for English.
          theme: AzmTheme.light(),
          builder: (context, child) => AzmScriptTheme(child: child!),
          home: const SizedBox(),
        ),
      );
      final theme = Theme.of(tester.element(find.byType(SizedBox)));
      expect(theme.textTheme.bodyMedium!.fontFamily, family);
      expect(theme.textTheme.titleLarge!.fontFamily, family);
      // Figures stay Outfit whichever script is showing.
      expect(theme.textTheme.displayLarge!.fontFamily, AzmTokens.latinFamily);
      // The component themes that carry a text role follow the swap too.
      expect(theme.tabBarTheme.labelStyle!.fontFamily, family);
      expect(theme.listTileTheme.titleTextStyle!.fontFamily, family);
      expect(theme.dialogTheme.titleTextStyle!.fontFamily, family);
      expect(
        theme.navigationBarTheme.labelTextStyle!.resolve(<WidgetState>{
          WidgetState.selected,
        })!.fontFamily,
        family,
      );
    });
  }

  // RP1: the roles carry the measured reference sizes and weights.
  test('the roles are the reference measurements', () {
    final t = AzmTheme.light(locale: const Locale('en')).textTheme;
    final expected = <String, (double, FontWeight)>{
      'displayLarge': (56, FontWeight.w700), // 00:11 (d120)
      'displayMedium': (44, FontWeight.w700), // 165.0 (d013)
      'displaySmall': (28, FontWeight.w700), // 76.3 kg (d063)
      'headlineLarge': (30, FontWeight.w700), // What's your gender? (d002)
      'headlineMedium': (28, FontWeight.w700), // Nice, you've… (d056)
      'headlineSmall': (24, FontWeight.w700), // REPORT (d063)
      'titleLarge': (19, FontWeight.w700), // History (d063)
      'titleMedium': (17, FontWeight.w700), // JUMPING JACKS list (d023)
      'titleSmall': (16, FontWeight.w700), // Belly fat burner HIIT (d067)
      'bodyLarge': (17, FontWeight.w400), // Workout Settings row (d077)
      'bodyMedium': (15, FontWeight.w400), // 25 secs (d079)
      'bodySmall': (14, FontWeight.w400), // 14 min • Beginner (d067)
      'labelLarge': (14, FontWeight.w700), // Log (d063)
      'labelSmall': (13, FontWeight.w500), // Training (d063)
    };
    final roles = _roles(t);
    for (final MapEntry(key: role, value: (size, weight)) in expected.entries) {
      expect(roles[role]!.fontSize, size, reason: role);
      expect(roles[role]!.fontWeight, weight, reason: role);
    }
  });
}
