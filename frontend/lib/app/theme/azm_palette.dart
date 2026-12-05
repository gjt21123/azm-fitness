import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

/// The colour sets the app can be drawn in.
enum AzmPaletteId {
  /// D-043 (owner, 2026-10-23): the design reference's colours, sampled by RP1
  /// from the private design captures and moved to the 1.8.0
  /// samples of the private design captures by RP1b (D-048)
  /// (UI_CONTRACT.md "Reference-parity tokens and components").
  reference,

  /// D-031's identity board (navy, terracotta orange, cream), as DS1 ported
  /// it. `docs/design/TOKENS.md` documents these values and their contrast.
  ds1,
}

/// **The one switch.** Every colour the app draws resolves through it: the
/// `AzmTokens` constants, the light and dark `ThemeData`, the
/// `AzmSurfaces` extension and the `core/ui` components. Changing the
/// palette later (D-043: "then change the colours") is this one edit, or
/// new values in [AzmReferencePalette].
const AzmPaletteId azmActivePalette = AzmPaletteId.reference;

/// True while [azmActivePalette] is the reference set. A constant, so the
/// `AzmTokens` colours stay usable in `const` widgets.
const bool azmReferencePaletteActive =
    azmActivePalette == AzmPaletteId.reference;

/// D-043's reference palette. "Sampled" values are the median of a flat
/// area (or the darkest pixels of a glyph) in the key screens named in the
/// comment: `dNNN` from the 1.3.2 pack (RP1), `pNNN` from the 1.8.0 pack
/// (RP1b, D-048). "Derived" values have no reference sample (the reference
/// draws no error state and no dark mode); they keep the sampled hue and
/// meet WCAG AA. "AA-adjusted" values move a 1.8.0 sample just far enough
/// to pass. UI_CONTRACT.md lists every value with its source and contrast,
/// and every deviation from a 1.8.0 sample.
abstract final class AzmReferencePalette {
  // --- Brand ---------------------------------------------------------------

  /// Solid controls: the selected day, the tab, the kg/lb toggle, "Done"
  /// pills, the selected nav item, blue figures and links (p002 nav, p033,
  /// p100, p113, p107).
  static const Color primary = Color(0xFF1D49F5);

  /// Left end of the gradient pills and the onboarding option (p022
  /// "البداية"). AA-adjusted: the sample `#62D2FA` gives a white label
  /// 1.7:1. RP1b darkened it along its own cyan hue to `#079FD6`, which
  /// read teal (PAR2 X7). DR1 (D-060 Q3): the start moves towards the
  /// reference's blue, to OKLCh hue 248° next to the middle stop's 252°,
  /// and is the colour at that hue closest to the sample (ΔOKLab 0.159)
  /// that keeps the bold white pill label at 3.0:1 (AA large text: the
  /// label is 21 sp bold). UI_CONTRACT "DR1 gradient start" has the table.
  static const Color primaryGradientStart = Color(0xFF389AEB);

  /// The gradient's middle stop (p022). AA-adjusted from `#489EF8`
  /// (2.8:1 under white) to 3.0:1, same hue.
  static const Color primaryGradientMid = Color(0xFF3A97F7);

  /// Right end of the same gradient (p022).
  static const Color primaryGradientEnd = Color(0xFF1F4CF5);

  /// The rest screen, top to bottom (p098).
  static const Color restGradientTop = Color(0xFF275CF6);
  static const Color restGradientBottom = Color(0xFF1F4EF5);

  /// Labels and glyphs on [primary] and on the gradient.
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// Light blue: the weekly-goal tint (README) and the ring around the
  /// current plan day (d097, sampled `#D4DAF4`; the README's `#C6D6FF` wins
  /// as the darker, more legible ring).
  static const Color primaryTint = Color(0xFFC6D6FF);

  /// A white wash on a blue surface: the rest screen's "+20s" pill (d035,
  /// sampled `#3372FF` over `#004BFF`) and the quit choices (d127).
  static const Color onPrimaryWash = Color(0x33FFFFFF);

  /// Derived: blue text and glyphs on the dark surfaces (dark mode, heroes).
  static const Color accentOnDark = Color(0xFF8AB0FF);

  /// Rings, progress fills and marks on a dark surface, and a selected
  /// edge on white: the gradient's middle stop [primaryGradientMid] (6.5:1
  /// on [ink], 3.0:1 on white, white glyphs on it 3.0:1).
  static const Color graphic = Color(0xFF3A97F7);

  // --- Light surfaces --------------------------------------------------------

  /// Page behind cards: Home, Report, Discover (d063, d096, d097 sheet).
  static const Color page = Color(0xFFF8F8F8);

  /// Cards, rows, sheets, dialogs, the bottom bar, the player page.
  static const Color card = Color(0xFFFFFFFF);

  /// The quiet fill: the kg/lb toggle track (d013), icon wells, skeletons.
  static const Color surfaceVariant = Color(0xFFF4F4F4);

  /// The plan's day circles (d097).
  static const Color chipFill = Color(0xFFE9E8ED);

  /// The coach message under the weekly goal (d096).
  static const Color bubble = Color(0xFFF0F0F0);

  /// The illustration well above the player (d120).
  static const Color mediaWell = Color(0xFFFAFAFA);

  /// The search field and an unselected body-focus area tab (p002, p065).
  static const Color searchFill = Color(0xFFEFF0F2);

  /// The selected area tab's fill, inside a [primary] edge (p065).
  static const Color tabSelectedFill = Color(0xFFEAEDF7);

  /// The quit choice over the player (p102), drawn opaque: the sampled
  /// translucent white over the white player page.
  static const Color quitOverlay = Color(0xFFF0F3FE);

  /// The quit choice's "restart" pill (p102).
  static const Color quitRestartFill = Color(0xFFE2E6F1);

  // --- Text ------------------------------------------------------------------

  /// Titles, timers, row titles, body (d063, d120, d077).
  static const Color textPrimary = Color(0xFF000000);

  /// Secondary copy: "Workout", "Kcal", "Skip", meta lines (d063, d120,
  /// d067; anti-aliased samples `#6E6E6E`–`#797979`, the darkest kept so it
  /// passes AA on [surfaceVariant]).
  static const Color textSecondary = Color(0xFF6E6E6E);

  /// Weekday letters, days still to come, chart labels (d063, d096). Below
  /// AA for small text, as in the reference: never essential copy.
  static const Color textTertiary = Color(0xFF8A8A8A);

  /// A disabled text action: "Previous" on the first exercise (d120).
  static const Color textDisabled = Color(0xFFAFAFAF);

  /// The search hint and the unselected area-tab label on [searchFill].
  /// AA-adjusted: the samples (p002 hint `#898A8C`, p065 tab `#7E7F81`)
  /// are 3.0–3.4:1; this is the lightest grey at 4.5:1 on [searchFill].
  static const Color searchText = Color(0xFF6D6D6D);

  /// The numbers in the plan's day circles (d097: the anti-aliased digits
  /// sample `#626A7E`, the week label `#5E6776`; the darker one passes AA
  /// on [chipFill]).
  static const Color chipText = Color(0xFF5E6776);

  // --- Lines and controls ------------------------------------------------------

  /// Dividers between rows and sections (d023, d067, d077).
  static const Color divider = Color(0xFFEEEEEE);

  /// The outlined pill's edge (d094 "switch to device TTS").
  static const Color outline = Color(0xFFE1E1E1);

  /// Progress and stepper tracks (d002).
  static const Color track = Color(0xFFECECEC);

  /// Chevrons and drag handles (d077, d023).
  static const Color chevron = Color(0xFFC5C5C5);

  /// A disabled pill (d002 "NEXT" before a choice).
  static const Color disabledFill = Color(0xFFCCCCCC);

  /// The bottom bar's top hairline (d063).
  static const Color hairline = Color(0xFFEAEAEA);

  /// The unselected glyph in the bottom bar (p002 `#888888`; 3.5:1 on
  /// [card], a graphic).
  static const Color navInactive = Color(0xFF888888);

  /// The unselected label in the bottom bar. AA-adjusted: the sample is the
  /// glyph's `#888888` (3.5:1); this is the lightest grey at 4.5:1 on
  /// [card].
  static const Color navInactiveLabel = Color(0xFF767676);

  /// The grey glyphs of the workout-settings rows (d079).
  static const Color rowIcon = Color(0xFF7A7A7A);

  /// The modal barrier: `#F8F8F8` dims to `#636363` (d094), 60 % black.
  static const Color scrim = Color(0x99000000);

  // --- Status ----------------------------------------------------------------

  /// Derived: error text and destructive actions on light (5.0:1 on white).
  static const Color danger = Color(0xFFD32F2F);

  /// Derived: the tile behind a destructive row.
  static const Color dangerTint = Color(0xFFFEF3F2);

  /// Derived: error text on the dark surfaces.
  static const Color dangerOnDark = Color(0xFFFF8A80);

  /// The streak flame (p002). Graphics only.
  static const Color warning = Color(0xFFEC5B5F);

  /// The selected feeling face (p107). Graphics only.
  static const Color rating = Color(0xFFF7CD45);

  /// The BMI "healthy" teal (d064). Graphics only.
  static const Color success = Color(0xFF65CFD7);

  // --- Dark surfaces -------------------------------------------------------------

  /// The near-black of the programme and workout heroes (d023, d097,
  /// d132); the dark-mode page.
  static const Color ink = Color(0xFF0A0A0C);

  /// Derived: raised dark surfaces (dark-mode cards, the player well).
  static const Color inkElevated = Color(0xFF1C1C1E);

  /// Dark controls and edges: the floating "Adjust" pill (d023).
  static const Color inkControl = Color(0xFF3E3E3E);

  /// Text on the dark surfaces and on [primary].
  static const Color onInk = Color(0xFFFFFFFF);

  /// Derived: secondary text on the dark surfaces (5.1:1 on [inkControl]).
  static const Color mutedOnDark = Color(0xFFB3B3B3);
}

/// D-031's identity board (DS1), kept as the alternate set. Values and
/// contrast pairs: `docs/design/TOKENS.md`. The roles DS1 never had (the
/// gradient, tints, the tertiary text) resolve to the nearest DS1 token.
abstract final class AzmDs1Palette {
  static const Color primary = Color(0xFFAA522E);
  static const Color primaryGradientStart = primary;
  static const Color primaryGradientMid = primary;
  static const Color primaryGradientEnd = primary;
  static const Color restGradientTop = primary;
  static const Color restGradientBottom = primary;
  static const Color onPrimary = Color(0xFFF4F0E8);
  static const Color primaryTint = Color(0xFFE5E1DA);
  static const Color onPrimaryWash = Color(0x33F4F0E8);
  static const Color accentOnDark = Color(0xFFF0A07A);
  static const Color graphic = Color(0xFFD8764D);

  static const Color page = Color(0xFFF4F0E8);
  static const Color card = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF4F0E8);
  static const Color chipFill = Color(0xFFE5E1DA);
  static const Color bubble = Color(0xFFF4F0E8);
  static const Color mediaWell = Color(0xFF123B44);
  static const Color searchFill = Color(0xFFF4F0E8);
  static const Color tabSelectedFill = Color(0xFFE5E1DA);
  static const Color quitOverlay = Color(0xFFF4F0E8);
  static const Color quitRestartFill = Color(0xFFE5E1DA);

  static const Color textPrimary = Color(0xFF24282A);
  static const Color textSecondary = Color(0xFF6B6B6B);
  static const Color textTertiary = Color(0xFF6B6B6B);
  static const Color textDisabled = Color(0xFFC2C2C2);
  static const Color searchText = Color(0xFF6B6B6B);
  static const Color chipText = Color(0xFF24282A);

  static const Color divider = Color(0xFFE5E1DA);
  static const Color outline = Color(0xFFE5E1DA);
  static const Color track = Color(0xFFE5E1DA);
  static const Color chevron = Color(0xFF6B6B6B);
  static const Color disabledFill = Color(0xFFC2C2C2);
  static const Color hairline = Color(0xFFE5E1DA);
  static const Color navInactive = Color(0xFF6B6B6B);
  static const Color navInactiveLabel = Color(0xFF6B6B6B);
  static const Color rowIcon = Color(0xFFAA522E);
  static const Color scrim = Color(0x8A000000);

  static const Color danger = Color(0xFFC62828);
  static const Color dangerTint = Color(0xFFFFEDF0);
  static const Color dangerOnDark = Color(0xFFF28B82);
  static const Color warning = Color(0xFFD8764D);
  static const Color rating = Color(0xFFD8764D);
  static const Color success = Color(0xFF2E7D32);

  static const Color ink = Color(0xFF0F3138);
  static const Color inkElevated = Color(0xFF123B44);
  static const Color inkControl = Color(0xFF1A4852);
  static const Color onInk = Color(0xFFF4F0E8);
  static const Color mutedOnDark = Color(0xFFB8B8B2);
}

/// One palette as a value, for the code that builds a theme from it
/// (`AzmTheme`, `AzmSurfaces`) and for tests that check both sets.
/// Screens read `AzmTokens`, which resolve to [active].
@immutable
class AzmPalette {
  const AzmPalette._({
    required this.id,
    required this.primary,
    required this.primaryGradientStart,
    required this.primaryGradientMid,
    required this.primaryGradientEnd,
    required this.restGradientTop,
    required this.restGradientBottom,
    required this.onPrimary,
    required this.primaryTint,
    required this.onPrimaryWash,
    required this.accentOnDark,
    required this.graphic,
    required this.page,
    required this.card,
    required this.surfaceVariant,
    required this.chipFill,
    required this.bubble,
    required this.mediaWell,
    required this.searchFill,
    required this.tabSelectedFill,
    required this.quitOverlay,
    required this.quitRestartFill,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.searchText,
    required this.chipText,
    required this.divider,
    required this.outline,
    required this.track,
    required this.chevron,
    required this.disabledFill,
    required this.hairline,
    required this.navInactive,
    required this.navInactiveLabel,
    required this.rowIcon,
    required this.scrim,
    required this.danger,
    required this.dangerTint,
    required this.dangerOnDark,
    required this.warning,
    required this.rating,
    required this.success,
    required this.ink,
    required this.inkElevated,
    required this.inkControl,
    required this.onInk,
    required this.mutedOnDark,
  });

  static const AzmPalette reference = AzmPalette._(
    id: AzmPaletteId.reference,
    primary: AzmReferencePalette.primary,
    primaryGradientStart: AzmReferencePalette.primaryGradientStart,
    primaryGradientMid: AzmReferencePalette.primaryGradientMid,
    primaryGradientEnd: AzmReferencePalette.primaryGradientEnd,
    restGradientTop: AzmReferencePalette.restGradientTop,
    restGradientBottom: AzmReferencePalette.restGradientBottom,
    onPrimary: AzmReferencePalette.onPrimary,
    primaryTint: AzmReferencePalette.primaryTint,
    onPrimaryWash: AzmReferencePalette.onPrimaryWash,
    accentOnDark: AzmReferencePalette.accentOnDark,
    graphic: AzmReferencePalette.graphic,
    page: AzmReferencePalette.page,
    card: AzmReferencePalette.card,
    surfaceVariant: AzmReferencePalette.surfaceVariant,
    chipFill: AzmReferencePalette.chipFill,
    bubble: AzmReferencePalette.bubble,
    mediaWell: AzmReferencePalette.mediaWell,
    searchFill: AzmReferencePalette.searchFill,
    tabSelectedFill: AzmReferencePalette.tabSelectedFill,
    quitOverlay: AzmReferencePalette.quitOverlay,
    quitRestartFill: AzmReferencePalette.quitRestartFill,
    textPrimary: AzmReferencePalette.textPrimary,
    textSecondary: AzmReferencePalette.textSecondary,
    textTertiary: AzmReferencePalette.textTertiary,
    textDisabled: AzmReferencePalette.textDisabled,
    searchText: AzmReferencePalette.searchText,
    chipText: AzmReferencePalette.chipText,
    divider: AzmReferencePalette.divider,
    outline: AzmReferencePalette.outline,
    track: AzmReferencePalette.track,
    chevron: AzmReferencePalette.chevron,
    disabledFill: AzmReferencePalette.disabledFill,
    hairline: AzmReferencePalette.hairline,
    navInactive: AzmReferencePalette.navInactive,
    navInactiveLabel: AzmReferencePalette.navInactiveLabel,
    rowIcon: AzmReferencePalette.rowIcon,
    scrim: AzmReferencePalette.scrim,
    danger: AzmReferencePalette.danger,
    dangerTint: AzmReferencePalette.dangerTint,
    dangerOnDark: AzmReferencePalette.dangerOnDark,
    warning: AzmReferencePalette.warning,
    rating: AzmReferencePalette.rating,
    success: AzmReferencePalette.success,
    ink: AzmReferencePalette.ink,
    inkElevated: AzmReferencePalette.inkElevated,
    inkControl: AzmReferencePalette.inkControl,
    onInk: AzmReferencePalette.onInk,
    mutedOnDark: AzmReferencePalette.mutedOnDark,
  );

  static const AzmPalette ds1 = AzmPalette._(
    id: AzmPaletteId.ds1,
    primary: AzmDs1Palette.primary,
    primaryGradientStart: AzmDs1Palette.primaryGradientStart,
    primaryGradientMid: AzmDs1Palette.primaryGradientMid,
    primaryGradientEnd: AzmDs1Palette.primaryGradientEnd,
    restGradientTop: AzmDs1Palette.restGradientTop,
    restGradientBottom: AzmDs1Palette.restGradientBottom,
    onPrimary: AzmDs1Palette.onPrimary,
    primaryTint: AzmDs1Palette.primaryTint,
    onPrimaryWash: AzmDs1Palette.onPrimaryWash,
    accentOnDark: AzmDs1Palette.accentOnDark,
    graphic: AzmDs1Palette.graphic,
    page: AzmDs1Palette.page,
    card: AzmDs1Palette.card,
    surfaceVariant: AzmDs1Palette.surfaceVariant,
    chipFill: AzmDs1Palette.chipFill,
    bubble: AzmDs1Palette.bubble,
    mediaWell: AzmDs1Palette.mediaWell,
    searchFill: AzmDs1Palette.searchFill,
    tabSelectedFill: AzmDs1Palette.tabSelectedFill,
    quitOverlay: AzmDs1Palette.quitOverlay,
    quitRestartFill: AzmDs1Palette.quitRestartFill,
    textPrimary: AzmDs1Palette.textPrimary,
    textSecondary: AzmDs1Palette.textSecondary,
    textTertiary: AzmDs1Palette.textTertiary,
    textDisabled: AzmDs1Palette.textDisabled,
    searchText: AzmDs1Palette.searchText,
    chipText: AzmDs1Palette.chipText,
    divider: AzmDs1Palette.divider,
    outline: AzmDs1Palette.outline,
    track: AzmDs1Palette.track,
    chevron: AzmDs1Palette.chevron,
    disabledFill: AzmDs1Palette.disabledFill,
    hairline: AzmDs1Palette.hairline,
    navInactive: AzmDs1Palette.navInactive,
    navInactiveLabel: AzmDs1Palette.navInactiveLabel,
    rowIcon: AzmDs1Palette.rowIcon,
    scrim: AzmDs1Palette.scrim,
    danger: AzmDs1Palette.danger,
    dangerTint: AzmDs1Palette.dangerTint,
    dangerOnDark: AzmDs1Palette.dangerOnDark,
    warning: AzmDs1Palette.warning,
    rating: AzmDs1Palette.rating,
    success: AzmDs1Palette.success,
    ink: AzmDs1Palette.ink,
    inkElevated: AzmDs1Palette.inkElevated,
    inkControl: AzmDs1Palette.inkControl,
    onInk: AzmDs1Palette.onInk,
    mutedOnDark: AzmDs1Palette.mutedOnDark,
  );

  /// The set [azmActivePalette] selects.
  static const AzmPalette active = azmReferencePaletteActive ? reference : ds1;

  final AzmPaletteId id;
  final Color primary;
  final Color primaryGradientStart;
  final Color primaryGradientMid;
  final Color primaryGradientEnd;
  final Color restGradientTop;
  final Color restGradientBottom;
  final Color onPrimary;
  final Color primaryTint;
  final Color onPrimaryWash;
  final Color accentOnDark;
  final Color graphic;
  final Color page;
  final Color card;
  final Color surfaceVariant;
  final Color chipFill;
  final Color bubble;
  final Color mediaWell;
  final Color searchFill;
  final Color tabSelectedFill;
  final Color quitOverlay;
  final Color quitRestartFill;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textDisabled;
  final Color searchText;
  final Color chipText;
  final Color divider;
  final Color outline;
  final Color track;
  final Color chevron;
  final Color disabledFill;
  final Color hairline;
  final Color navInactive;
  final Color navInactiveLabel;
  final Color rowIcon;
  final Color scrim;
  final Color danger;
  final Color dangerTint;
  final Color dangerOnDark;
  final Color warning;
  final Color rating;
  final Color success;
  final Color ink;
  final Color inkElevated;
  final Color inkControl;
  final Color onInk;
  final Color mutedOnDark;

  /// The pill and selected-option gradient, left to right in both reading
  /// directions (the reference does not mirror it: d120 Arabic, d034
  /// English).
  LinearGradient get primaryGradient => LinearGradient(
    colors: <Color>[
      primaryGradientStart,
      primaryGradientMid,
      primaryGradientEnd,
    ],
  );

  /// The selected chip, segment and day: a filled [primary] with
  /// [onPrimary] in the reference (d013, d005, d096); DS1 kept its quiet
  /// cream selection.
  Color get selectedFill =>
      id == AzmPaletteId.reference ? primary : surfaceVariant;

  Color get onSelectedFill => id == AzmPaletteId.reference ? onPrimary : ink;
}
