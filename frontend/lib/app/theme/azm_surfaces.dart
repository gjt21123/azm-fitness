import 'package:flutter/material.dart';

import 'azm_palette.dart';
import 'azm_tokens.dart';

/// The theme-aware half of the palette.
///
/// [AzmTokens] holds fixed values; this extension says which of them a
/// *surface role* resolves to in each brightness. Before SF0, twenty-five
/// container sites hardcoded `AzmTokens.card` (pure white) while the text
/// inside them followed `Theme.of(context)`, which is near-white in dark —
/// the app-wide dark-mode break the owner's field test of 2026-09-10
/// recorded as DEF-03.
///
/// The rule this encodes: **no theme-coloured text on a fixed light surface,
/// and no fixed light surface under theme-coloured text.** A container that
/// holds theme text asks for [card]/[cardBorder]; a deliberately dark `ink`
/// card keeps its fixed white text and only gains [inkEdge] so it does not
/// dissolve into the dark ground.
///
/// RP1 (D-043): every value comes from an [AzmPalette] (the active one
/// unless a test asks for another). The reference draws its cards without
/// an edge, so `AzmCard` and the card theme use [cardEdge], the card colour
/// itself in light: the 1 px stays (no layout shift) and is invisible.
/// [cardBorder] stays the visible 1 px line the screens draw for footers,
/// outlines and unselected options. RP1 added [cardEdge], [divider],
/// [chipFill], [chipText], [bubble] and [tertiaryText].
@immutable
class AzmSurfaces extends ThemeExtension<AzmSurfaces> {
  const AzmSurfaces({
    required this.card,
    required this.cardBorder,
    required this.cardEdge,
    required this.surfaceMuted,
    required this.track,
    required this.mutedText,
    required this.inkEdge,
    required this.accent,
    required this.divider,
    required this.chipFill,
    required this.chipText,
    required this.bubble,
    required this.tertiaryText,
  });

  /// Light: white cards on the page.
  factory AzmSurfaces.lightOf(AzmPalette palette) => AzmSurfaces(
    card: palette.card,
    cardBorder: palette.divider,
    cardEdge: palette.id == AzmPaletteId.reference
        ? palette.card
        : palette.divider,
    surfaceMuted: palette.surfaceVariant,
    track: palette.track,
    mutedText: palette.textSecondary,
    inkEdge: null,
    accent: palette.primary,
    divider: palette.divider,
    chipFill: palette.chipFill,
    chipText: palette.chipText,
    bubble: palette.bubble,
    tertiaryText: palette.textTertiary,
  );

  /// Dark: the ink ladder (`ink` → `inkElevated` → `inkControl`).
  ///
  /// `mutedOnDark` rather than the light secondary grey, which is below
  /// WCAG AA 4.5:1 on every dark step.
  factory AzmSurfaces.darkOf(AzmPalette palette) => AzmSurfaces(
    card: palette.inkElevated,
    cardBorder: palette.inkControl,
    cardEdge: palette.inkControl,
    surfaceMuted: palette.inkControl,
    track: palette.inkControl,
    mutedText: palette.mutedOnDark,
    inkEdge: palette.inkControl,
    accent: palette.accentOnDark,
    divider: palette.inkControl,
    chipFill: palette.inkControl,
    chipText: palette.mutedOnDark,
    bubble: palette.inkControl,
    tertiaryText: palette.mutedOnDark,
  );

  /// The active palette's light set.
  static final AzmSurfaces light = AzmSurfaces.lightOf(AzmPalette.active);

  /// The active palette's dark set.
  static final AzmSurfaces dark = AzmSurfaces.darkOf(AzmPalette.active);

  /// The set for [brightness] in [palette] (the active one by default).
  static AzmSurfaces forBrightness(
    Brightness brightness, [
    AzmPalette palette = AzmPalette.active,
  ]) => brightness == Brightness.light
      ? AzmSurfaces.lightOf(palette)
      : AzmSurfaces.darkOf(palette);

  /// The set the ambient theme carries. Falls back to [light] so a widget
  /// pumped under a bare `ThemeData` still renders.
  static AzmSurfaces of(BuildContext context) =>
      Theme.of(context).extension<AzmSurfaces>() ??
      forBrightness(Theme.of(context).brightness);

  /// The fill of a card that holds theme-coloured text.
  final Color card;

  /// A visible 1 px line on a light surface: footer edges, outlines,
  /// unselected options.
  final Color cardBorder;

  /// The 1 px edge of an `AzmCard`: invisible in the reference palette
  /// (flat cards, d063), the DS1 border otherwise, the dark edge in dark.
  final Color cardEdge;

  /// A quieter fill inside a card: selected options, icon tiles, plan rows.
  final Color surfaceMuted;

  /// The unfilled part of a progress bar. `AzmTokens.track` is a light grey;
  /// left fixed it paints a solid white bar across a dark card whenever the
  /// value is still zero.
  final Color track;

  /// Secondary text and icons. Replaces bare `AzmTokens.muted`, which is
  /// only legible on a light ground.
  final Color mutedText;

  /// The edge an `AzmTokens.ink` card needs to stay visible on the dark
  /// ground. Null in light, where the card already contrasts with the page.
  final Color? inkEdge;

  /// Accent text and glyphs on a theme surface: the palette's primary on
  /// light, its light accent on the dark ladder (the primary as text on a
  /// dark card is below AA in both palettes).
  final Color accent;

  /// Dividers between rows and sections.
  final Color divider;

  /// A day circle in the plan, and its number.
  final Color chipFill;
  final Color chipText;

  /// The coach message bubble.
  final Color bubble;

  /// Weekday letters and days to come. Not for essential copy.
  final Color tertiaryText;

  /// Ready-made border for an `ink` card drawn with a [BoxDecoration].
  ///
  /// Null in light on purpose: a `Container` adds its border's dimensions to
  /// its padding, so returning a transparent border instead would shift
  /// every light layout by a pixel for no visual gain.
  Border? get inkCardBorder {
    final edge = inkEdge;
    return edge == null ? null : Border.all(color: edge);
  }

  /// The same edge for an `ink` card drawn with a [Material] `shape`, where
  /// the side is painted over the fill and never affects layout — so it can
  /// be given unconditionally, `ink` on `ink` being invisible in light.
  BorderSide get inkCardSide => BorderSide(color: inkEdge ?? AzmTokens.ink);

  @override
  AzmSurfaces copyWith({
    Color? card,
    Color? cardBorder,
    Color? cardEdge,
    Color? surfaceMuted,
    Color? track,
    Color? mutedText,
    Color? inkEdge,
    Color? accent,
    Color? divider,
    Color? chipFill,
    Color? chipText,
    Color? bubble,
    Color? tertiaryText,
  }) {
    return AzmSurfaces(
      card: card ?? this.card,
      cardBorder: cardBorder ?? this.cardBorder,
      cardEdge: cardEdge ?? this.cardEdge,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      track: track ?? this.track,
      mutedText: mutedText ?? this.mutedText,
      inkEdge: inkEdge ?? this.inkEdge,
      accent: accent ?? this.accent,
      divider: divider ?? this.divider,
      chipFill: chipFill ?? this.chipFill,
      chipText: chipText ?? this.chipText,
      bubble: bubble ?? this.bubble,
      tertiaryText: tertiaryText ?? this.tertiaryText,
    );
  }

  @override
  AzmSurfaces lerp(covariant ThemeExtension<AzmSurfaces>? other, double t) {
    if (other is! AzmSurfaces) return this;
    return AzmSurfaces(
      card: Color.lerp(card, other.card, t) ?? card,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      cardEdge: Color.lerp(cardEdge, other.cardEdge, t) ?? cardEdge,
      surfaceMuted:
          Color.lerp(surfaceMuted, other.surfaceMuted, t) ?? surfaceMuted,
      track: Color.lerp(track, other.track, t) ?? track,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
      inkEdge: Color.lerp(inkEdge, other.inkEdge, t),
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      divider: Color.lerp(divider, other.divider, t) ?? divider,
      chipFill: Color.lerp(chipFill, other.chipFill, t) ?? chipFill,
      chipText: Color.lerp(chipText, other.chipText, t) ?? chipText,
      bubble: Color.lerp(bubble, other.bubble, t) ?? bubble,
      tertiaryText:
          Color.lerp(tertiaryText, other.tertiaryText, t) ?? tertiaryText,
    );
  }
}

/// `context.azmSurfaces.card` at the call sites.
extension AzmSurfacesContext on BuildContext {
  AzmSurfaces get azmSurfaces => AzmSurfaces.of(this);
}
