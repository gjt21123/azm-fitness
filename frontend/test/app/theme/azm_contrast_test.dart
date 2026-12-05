import 'dart:io';
import 'dart:math' as math;

import 'package:azm_app/app/theme/azm_palette.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DS1 (D-031): contrast is checked by a test.
///
/// Two tables, two palettes (RP1, D-043). The "Contrast pairs" table in
/// `docs/design/TOKENS.md` documents the DS1 identity set, now the alternate
/// palette; the "Reference contrast pairs" table in
/// `docs/design/UI_CONTRACT.md` documents the reference set. Every row is
/// checked two ways: the computed WCAG 2.x ratio must reach the row's
/// minimum (4.5 for text, 3 for large text and graphics), and it must match
/// the ratio the row prints, so neither document can drift from the code.
/// A token name the test does not know fails the test instead of being
/// skipped.
const Map<String, Color> _ds1 = <String, Color>{
  'azm.ink': AzmDs1Palette.ink,
  'azm.surface': AzmDs1Palette.onInk,
  'azm.action': AzmDs1Palette.primary,
  'azm.brandOrange': AzmDs1Palette.graphic,
  'azm.actionOnDark': AzmDs1Palette.accentOnDark,
  'azm.charcoal': AzmDs1Palette.textPrimary,
  'azm.border': AzmDs1Palette.divider,
  'azm.muted': AzmDs1Palette.textSecondary,
  'azm.disabled': AzmDs1Palette.disabledFill,
  'azm.card': AzmDs1Palette.card,
  'azm.danger': AzmDs1Palette.danger,
  'azm.dangerOnDark': AzmDs1Palette.dangerOnDark,
  'azm.mutedOnDark': AzmDs1Palette.mutedOnDark,
  'azm.surfaceVariant': AzmDs1Palette.surfaceVariant,
  'azm.track': AzmDs1Palette.track,
  'azm.inkElevated': AzmDs1Palette.inkElevated,
  'azm.inkControl': AzmDs1Palette.inkControl,
  'azm.dangerTint': AzmDs1Palette.dangerTint,
};

const Map<String, Color> _reference = <String, Color>{
  'ref.primary': AzmReferencePalette.primary,
  'ref.primaryGradientStart': AzmReferencePalette.primaryGradientStart,
  'ref.primaryGradientMid': AzmReferencePalette.primaryGradientMid,
  'ref.primaryGradientEnd': AzmReferencePalette.primaryGradientEnd,
  'ref.restGradientTop': AzmReferencePalette.restGradientTop,
  'ref.restGradientBottom': AzmReferencePalette.restGradientBottom,
  'ref.onPrimary': AzmReferencePalette.onPrimary,
  'ref.primaryTint': AzmReferencePalette.primaryTint,
  'ref.accentOnDark': AzmReferencePalette.accentOnDark,
  'ref.graphic': AzmReferencePalette.graphic,
  'ref.page': AzmReferencePalette.page,
  'ref.card': AzmReferencePalette.card,
  'ref.surfaceVariant': AzmReferencePalette.surfaceVariant,
  'ref.chipFill': AzmReferencePalette.chipFill,
  'ref.bubble': AzmReferencePalette.bubble,
  'ref.searchFill': AzmReferencePalette.searchFill,
  'ref.searchText': AzmReferencePalette.searchText,
  'ref.tabSelectedFill': AzmReferencePalette.tabSelectedFill,
  'ref.quitOverlay': AzmReferencePalette.quitOverlay,
  'ref.quitRestartFill': AzmReferencePalette.quitRestartFill,
  'ref.textPrimary': AzmReferencePalette.textPrimary,
  'ref.textSecondary': AzmReferencePalette.textSecondary,
  'ref.textTertiary': AzmReferencePalette.textTertiary,
  'ref.chipText': AzmReferencePalette.chipText,
  'ref.track': AzmReferencePalette.track,
  'ref.navInactive': AzmReferencePalette.navInactive,
  'ref.navInactiveLabel': AzmReferencePalette.navInactiveLabel,
  'ref.rowIcon': AzmReferencePalette.rowIcon,
  'ref.warning': AzmReferencePalette.warning,
  'ref.danger': AzmReferencePalette.danger,
  'ref.dangerTint': AzmReferencePalette.dangerTint,
  'ref.dangerOnDark': AzmReferencePalette.dangerOnDark,
  'ref.ink': AzmReferencePalette.ink,
  'ref.inkElevated': AzmReferencePalette.inkElevated,
  'ref.inkControl': AzmReferencePalette.inkControl,
  'ref.onInk': AzmReferencePalette.onInk,
  'ref.mutedOnDark': AzmReferencePalette.mutedOnDark,
};

/// WCAG 2.x contrast ratio. [Color.computeLuminance] is the WCAG relative
/// luminance.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

class _Pair {
  const _Pair(this.fg, this.bg, this.min, this.printed, this.line);

  final String fg;
  final String bg;
  final double min;
  final double printed;
  final String line;
}

/// Rows of the first table after the [heading] in [path]:
/// `| \`fg\` | \`bg\` | min | ratio | use |`.
List<_Pair> _readPairs(String path, String heading) {
  final file = File(path);
  if (!file.existsSync()) throw StateError('run from frontend/: ${file.path}');
  final lines = file.readAsLinesSync();
  final start = lines.indexWhere((l) => l.startsWith(heading));
  if (start == -1) throw StateError('$path lost its contrast table');

  final pairs = <_Pair>[];
  var inTable = false;
  for (final line in lines.skip(start + 1)) {
    if (!line.startsWith('|')) {
      if (inTable) break;
      continue;
    }
    inTable = true;
    final cells = line
        .split('|')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    if (!cells.first.startsWith('`')) continue; // header and divider
    pairs.add(
      _Pair(
        cells[0].replaceAll('`', ''),
        cells[1].replaceAll('`', ''),
        double.parse(cells[2]),
        double.parse(cells[3]),
        line,
      ),
    );
  }
  return pairs;
}

void _checkTable(String name, List<_Pair> pairs, Map<String, Color> tokens) {
  group(name, () {
    test('the table is not empty', () {
      expect(pairs.length, greaterThanOrEqualTo(30));
    });

    for (final pair in pairs) {
      test('${pair.fg} on ${pair.bg} ≥ ${pair.min}', () {
        final fg = tokens[pair.fg];
        final bg = tokens[pair.bg];
        expect(fg, isNotNull, reason: 'unknown token in: ${pair.line}');
        expect(bg, isNotNull, reason: 'unknown token in: ${pair.line}');
        expect(
          pair.min,
          anyOf(3.0, 4.5),
          reason: 'WCAG AA minimums are 4.5 (text) and 3 (large text, UI)',
        );

        final ratio = contrast(fg!, bg!);
        expect(ratio, greaterThanOrEqualTo(pair.min), reason: pair.line);
        expect(
          ratio,
          closeTo(pair.printed, 0.01),
          reason: 'the document prints a different ratio: ${pair.line}',
        );
      });
    }
  });
}

void main() {
  _checkTable(
    'TOKENS.md contrast pairs (DS1 palette)',
    _readPairs('../docs/design/TOKENS.md', '### Contrast pairs'),
    _ds1,
  );
  _checkTable(
    'UI_CONTRACT.md reference contrast pairs (reference palette)',
    _readPairs('../docs/design/UI_CONTRACT.md', '### Reference contrast pairs'),
    _reference,
  );

  test('the one switch drives every token', () {
    const palette = AzmPalette.active;
    expect(palette.id, azmActivePalette);
    expect(AzmTokens.action, palette.primary);
    expect(AzmTokens.ink, palette.ink);
    expect(AzmTokens.surface, palette.onInk);
    expect(AzmTokens.page, palette.page);
    expect(AzmTokens.muted, palette.textSecondary);
    expect(AzmTheme.light().colorScheme.surface, palette.page);
    expect(AzmTheme.dark().scaffoldBackgroundColor, palette.ink);
    expect(AzmSurfaces.light.accent, palette.primary);
  });

  group('theme roles resolve to tested pairs', () {
    for (final palette in const <AzmPalette>[
      AzmPalette.reference,
      AzmPalette.ds1,
    ]) {
      for (final brightness in Brightness.values) {
        test('${palette.id.name} $brightness text on its surfaces is AA', () {
          final theme = brightness == Brightness.light
              ? AzmTheme.light(palette: palette)
              : AzmTheme.dark(palette: palette);
          final scheme = theme.colorScheme;
          final surfaces = AzmSurfaces.forBrightness(brightness, palette);

          final checks = <String, (Color, Color)>{
            'onSurface/surface': (scheme.onSurface, scheme.surface),
            'onSurface/card': (scheme.onSurface, surfaces.card),
            'mutedText/surface': (surfaces.mutedText, scheme.surface),
            'mutedText/card': (surfaces.mutedText, surfaces.card),
            'mutedText/surfaceMuted': (
              surfaces.mutedText,
              surfaces.surfaceMuted,
            ),
            'accent/surface': (surfaces.accent, scheme.surface),
            'accent/card': (surfaces.accent, surfaces.card),
            // Icon tiles and selected fills hold accent glyphs too.
            'accent/surfaceMuted': (surfaces.accent, surfaces.surfaceMuted),
            'onPrimary/primary': (scheme.onPrimary, scheme.primary),
            'onSecondaryContainer/secondaryContainer': (
              scheme.onSecondaryContainer,
              scheme.secondaryContainer,
            ),
            'error/surface': (scheme.error, scheme.surface),
            'error/card': (scheme.error, surfaces.card),
            'onError/error': (scheme.onError, scheme.error),
          };
          for (final MapEntry(key: name, value: (fg, bg)) in checks.entries) {
            expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: name);
          }

          // Graphics (WCAG 1.4.11, 3:1): accent progress fills on their
          // track, and accent selection borders against the card they edge.
          final graphics = <String, (Color, Color)>{
            'accent/track': (surfaces.accent, surfaces.track),
            'accent/cardBorder': (surfaces.accent, surfaces.cardBorder),
          };
          for (final MapEntry(key: name, value: (fg, bg)) in graphics.entries) {
            expect(contrast(fg, bg), greaterThanOrEqualTo(3), reason: name);
          }

          // The bottom bar (RP1b-D02): the unselected label is text (4.5),
          // its glyph a graphic (3), both on the bar's card colour.
          final nav = theme.navigationBarTheme;
          final label = nav.labelTextStyle!.resolve(<WidgetState>{})!.color!;
          final glyph = nav.iconTheme!.resolve(<WidgetState>{})!.color!;
          expect(
            contrast(label, surfaces.card),
            greaterThanOrEqualTo(4.5),
            reason: 'unselected nav label',
          );
          expect(
            contrast(glyph, surfaces.card),
            greaterThanOrEqualTo(3),
            reason: 'unselected nav glyph',
          );

          final button = theme.filledButtonTheme.style!;
          final fill = button.backgroundColor!.resolve(<WidgetState>{})!;
          final onFill = button.foregroundColor!.resolve(<WidgetState>{})!;
          expect(contrast(onFill, fill), greaterThanOrEqualTo(4.5));
        });
      }
    }
  });

  // DS1 review: the dark-mode accent replaced the primary as text on the
  // dark ladder. In both palettes it must clear 4.5:1 as text on every dark
  // step a theme surface can be, and the light primary must not be what
  // dark mode draws.
  for (final palette in const <AzmPalette>[
    AzmPalette.reference,
    AzmPalette.ds1,
  ]) {
    test('the ${palette.id.name} dark accent clears AA on every dark step', () {
      final accent = AzmSurfaces.darkOf(palette).accent;
      for (final (name, step) in <(String, Color)>[
        ('ink', palette.ink),
        ('inkElevated', palette.inkElevated),
        ('inkControl', palette.inkControl),
      ]) {
        expect(contrast(accent, step), greaterThanOrEqualTo(4.5), reason: name);
      }
      expect(accent, isNot(palette.primary));
      expect(contrast(palette.primary, palette.inkElevated), lessThan(4.5));
    });
  }

  // RP1b (D-048): every stop of the pill gradient carries the white pill
  // label (large text, 3:1), in both palettes.
  for (final palette in const <AzmPalette>[
    AzmPalette.reference,
    AzmPalette.ds1,
  ]) {
    test('the ${palette.id.name} pill gradient holds a white label', () {
      for (final stop in palette.primaryGradient.colors) {
        expect(
          contrast(palette.onPrimary, stop),
          greaterThanOrEqualTo(3),
          reason: '$stop',
        );
      }
    });
  }

  group('the identity-board orange (DS1)', () {
    // Graphics only (D-031). These are the failures that ruled it out as a
    // text or label colour; if a later token change "fixes" one of them,
    // TOKENS.md's usage rule needs revisiting, not this test.
    test('fails as text on cream and under a white label', () {
      expect(contrast(AzmDs1Palette.graphic, AzmDs1Palette.onInk), lessThan(3));
      expect(
        contrast(AzmDs1Palette.card, AzmDs1Palette.graphic),
        lessThan(4.5),
      );
    });
  });
}
