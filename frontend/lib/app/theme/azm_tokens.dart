import 'package:flutter/widgets.dart';

import 'azm_palette.dart';

const bool _ref = azmReferencePaletteActive;

/// Design tokens.
///
/// **D-043 (owner, 2026-10-23), RP1:** the app matches the design reference
/// (the private design captures) in colour, type scale and component
/// geometry. RP1b (D-048) moved the colours to the 1.8.0 pack
/// (the private design captures). Every value below is measured from the key screens; the
/// measurements and their sources are in `docs/design/UI_CONTRACT.md`,
/// "Reference-parity tokens and components".
///
/// Colours come from the palette [azmActivePalette] selects (the reference
/// set, or D-031's DS1 identity board kept as the alternate). They stay
/// `const`, so a `const` widget that names one keeps compiling. The v1/DS1
/// names stay so no screen changes; under the reference set they mean:
/// [ink] the near-black heroes and dark-mode page, [surface] white text on
/// them, [action] the reference blue, [brandOrange] the bright blue of
/// rings and selected edges.
///
/// Radii, type sizes and component sizes are the reference's in both
/// palettes: only colours switch.
///
/// Contrast is checked by a test: `test/app/theme/azm_contrast_test.dart`
/// checks TOKENS.md's pairs against the DS1 set and UI_CONTRACT.md's pairs
/// against the reference set.
class AzmTokens {
  const AzmTokens._();

  // --- Colours: the DS1 names --------------------------------------------------

  /// The dark brand surface (heroes, launch, the player before RP3) and
  /// the dark-mode page. Reference: hero near-black. DS1: navy.
  static const Color ink = _ref ? AzmReferencePalette.ink : AzmDs1Palette.ink;

  /// Text and glyphs on [ink] and on [action]; the light pill on a dark or
  /// blue surface. Reference: white. DS1: cream (also its light page).
  static const Color surface = _ref
      ? AzmReferencePalette.onInk
      : AzmDs1Palette.onInk;

  /// The primary fill and accent text on light. Reference: `#1D49F5`.
  static const Color action = _ref
      ? AzmReferencePalette.primary
      : AzmDs1Palette.primary;

  /// Graphics only: rings, progress fills and marks on [ink], a selected
  /// edge on white. Reference: the gradient's middle blue `#3A97F7`. DS1: the board
  /// orange.
  static const Color brandOrange = _ref
      ? AzmReferencePalette.graphic
      : AzmDs1Palette.graphic;

  /// Accent text or glyphs on [ink] and dark mode.
  static const Color actionOnDark = _ref
      ? AzmReferencePalette.accentOnDark
      : AzmDs1Palette.accentOnDark;

  /// Body text on light surfaces.
  static const Color charcoal = _ref
      ? AzmReferencePalette.textPrimary
      : AzmDs1Palette.textPrimary;

  /// Dividers and card borders on light.
  static const Color border = _ref
      ? AzmReferencePalette.divider
      : AzmDs1Palette.divider;

  /// Secondary copy on light surfaces.
  static const Color muted = _ref
      ? AzmReferencePalette.textSecondary
      : AzmDs1Palette.textSecondary;

  /// A disabled fill.
  static const Color disabled = _ref
      ? AzmReferencePalette.disabledFill
      : AzmDs1Palette.disabledFill;

  /// Cards, rows, sheets and the bottom bar on light.
  static const Color card = _ref
      ? AzmReferencePalette.card
      : AzmDs1Palette.card;

  /// Destructive actions, error text and icons on light.
  static const Color danger = _ref
      ? AzmReferencePalette.danger
      : AzmDs1Palette.danger;

  /// Error text and icons on [ink].
  static const Color dangerOnDark = _ref
      ? AzmReferencePalette.dangerOnDark
      : AzmDs1Palette.dangerOnDark;

  /// Secondary copy on [ink], and the inactive glyph in dark.
  static const Color mutedOnDark = _ref
      ? AzmReferencePalette.mutedOnDark
      : AzmDs1Palette.mutedOnDark;

  /// The quiet fill: selected options, icon tiles, skeletons.
  static const Color surfaceVariant = _ref
      ? AzmReferencePalette.surfaceVariant
      : AzmDs1Palette.surfaceVariant;

  /// Progress track on a light card.
  static const Color track = _ref
      ? AzmReferencePalette.track
      : AzmDs1Palette.track;

  /// Raised [ink]: dark-mode cards and the player media well.
  static const Color inkElevated = _ref
      ? AzmReferencePalette.inkElevated
      : AzmDs1Palette.inkElevated;

  /// Controls, tracks and edges on [ink].
  static const Color inkControl = _ref
      ? AzmReferencePalette.inkControl
      : AzmDs1Palette.inkControl;

  /// The tile behind a destructive row.
  static const Color dangerTint = _ref
      ? AzmReferencePalette.dangerTint
      : AzmDs1Palette.dangerTint;

  // --- Colours: the reference roles (RP1) ----------------------------------------
  // Light-surface values. Theme-aware code reads `AzmSurfaces` instead.

  /// The page behind cards (`#F8F8F8`).
  static const Color page = _ref
      ? AzmReferencePalette.page
      : AzmDs1Palette.page;

  /// Left end of the pill gradient (`#389AEB`: DR1, D-060 Q3, the start
  /// moved from RP1b's teal `#079FD6` towards the reference blue, 3.0:1
  /// under the bold white label).
  static const Color primaryGradientStart = _ref
      ? AzmReferencePalette.primaryGradientStart
      : AzmDs1Palette.primaryGradientStart;

  /// Middle stop of the pill gradient (`#3A97F7`).
  static const Color primaryGradientMid = _ref
      ? AzmReferencePalette.primaryGradientMid
      : AzmDs1Palette.primaryGradientMid;

  /// Right end of the pill gradient (`#1F4CF5`).
  static const Color primaryGradientEnd = _ref
      ? AzmReferencePalette.primaryGradientEnd
      : AzmDs1Palette.primaryGradientEnd;

  /// The pill and selected-option gradient, left to right in both reading
  /// directions (the reference does not mirror it).
  static const LinearGradient primaryGradient = LinearGradient(
    colors: <Color>[
      primaryGradientStart,
      primaryGradientMid,
      primaryGradientEnd,
    ],
  );

  /// The rest screen's ends, top (`#275CF6`) and bottom (`#1F4EF5`).
  static const Color restGradientTop = _ref
      ? AzmReferencePalette.restGradientTop
      : AzmDs1Palette.restGradientTop;
  static const Color restGradientBottom = _ref
      ? AzmReferencePalette.restGradientBottom
      : AzmDs1Palette.restGradientBottom;

  /// The full-screen blue of the rest screen (p098) and the quit reasons
  /// step: top to bottom.
  static const LinearGradient primaryScreenGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[restGradientTop, restGradientBottom],
  );

  /// The light quit choice over the player (`#F0F3FE`, p102).
  static const Color quitOverlay = _ref
      ? AzmReferencePalette.quitOverlay
      : AzmDs1Palette.quitOverlay;

  /// The quit choice's "restart" pill (`#E2E6F1`, p102).
  static const Color quitRestartFill = _ref
      ? AzmReferencePalette.quitRestartFill
      : AzmDs1Palette.quitRestartFill;

  /// The search field and an unselected area tab (`#EFF0F2`).
  static const Color searchFill = _ref
      ? AzmReferencePalette.searchFill
      : AzmDs1Palette.searchFill;

  /// The search hint and unselected area-tab label on [searchFill]
  /// (`#6D6D6D`, 4.5:1).
  static const Color searchText = _ref
      ? AzmReferencePalette.searchText
      : AzmDs1Palette.searchText;

  /// The selected area tab's fill (`#EAEDF7`), inside an [action] edge.
  static const Color tabSelectedFill = _ref
      ? AzmReferencePalette.tabSelectedFill
      : AzmDs1Palette.tabSelectedFill;

  /// Light blue tint: the weekly goal, the current plan day's ring.
  static const Color primaryTint = _ref
      ? AzmReferencePalette.primaryTint
      : AzmDs1Palette.primaryTint;

  /// A white wash on blue: "+20s", the quit choices.
  static const Color onPrimaryWash = _ref
      ? AzmReferencePalette.onPrimaryWash
      : AzmDs1Palette.onPrimaryWash;

  /// Titles, timers and body text (`#000000`).
  static const Color textPrimary = charcoal;

  /// Secondary copy (`#6E6E6E`); same as [muted].
  static const Color textSecondary = muted;

  /// Weekday letters and days to come. Not for essential copy.
  static const Color textTertiary = _ref
      ? AzmReferencePalette.textTertiary
      : AzmDs1Palette.textTertiary;

  /// A disabled text action.
  static const Color textDisabled = _ref
      ? AzmReferencePalette.textDisabled
      : AzmDs1Palette.textDisabled;

  /// The plan's day circles and their numbers.
  static const Color chipFill = _ref
      ? AzmReferencePalette.chipFill
      : AzmDs1Palette.chipFill;
  static const Color chipText = _ref
      ? AzmReferencePalette.chipText
      : AzmDs1Palette.chipText;

  /// The coach message bubble.
  static const Color bubble = _ref
      ? AzmReferencePalette.bubble
      : AzmDs1Palette.bubble;

  /// The illustration well above the player.
  static const Color mediaWell = _ref
      ? AzmReferencePalette.mediaWell
      : AzmDs1Palette.mediaWell;

  /// The outlined pill's edge.
  static const Color outline = _ref
      ? AzmReferencePalette.outline
      : AzmDs1Palette.outline;

  /// Chevrons and drag handles.
  static const Color chevron = _ref
      ? AzmReferencePalette.chevron
      : AzmDs1Palette.chevron;

  /// The bottom bar's top hairline.
  static const Color hairline = _ref
      ? AzmReferencePalette.hairline
      : AzmDs1Palette.hairline;

  /// The unselected bottom-bar glyph (`#888888`, a graphic).
  static const Color navInactive = _ref
      ? AzmReferencePalette.navInactive
      : AzmDs1Palette.navInactive;

  /// The unselected bottom-bar label (`#767676`, 4.5:1 on the bar).
  static const Color navInactiveLabel = _ref
      ? AzmReferencePalette.navInactiveLabel
      : AzmDs1Palette.navInactiveLabel;

  /// The grey glyph of a settings row.
  static const Color rowIcon = _ref
      ? AzmReferencePalette.rowIcon
      : AzmDs1Palette.rowIcon;

  /// The modal barrier.
  static const Color scrim = _ref
      ? AzmReferencePalette.scrim
      : AzmDs1Palette.scrim;

  /// Graphics only: the streak flame, the feeling face, the healthy BMI.
  static const Color warning = _ref
      ? AzmReferencePalette.warning
      : AzmDs1Palette.warning;
  static const Color rating = _ref
      ? AzmReferencePalette.rating
      : AzmDs1Palette.rating;
  static const Color success = _ref
      ? AzmReferencePalette.success
      : AzmDs1Palette.success;

  /// PF4 (p002, p016): the reference gives each challenge card its own
  /// colour. Index 0 is the pill gradient (the card's colour before PF4);
  /// every other pair is AZM's own and keeps white text at 4.5:1 or more on
  /// both ends (`test/features/home/pf4_home_parity_test.dart`). The same
  /// in both palettes, like [bmiScale].
  static const List<LinearGradient> programGradients = <LinearGradient>[
    primaryGradient,
    LinearGradient(colors: <Color>[Color(0xFF6D28D9), Color(0xFF4C1D95)]),
    LinearGradient(colors: <Color>[Color(0xFF0F766E), Color(0xFF115E59)]),
    LinearGradient(colors: <Color>[Color(0xFFBE123C), Color(0xFF9F1239)]),
    LinearGradient(colors: <Color>[Color(0xFF15803D), Color(0xFF166534)]),
    LinearGradient(colors: <Color>[Color(0xFFC2410C), Color(0xFF9A3412)]),
    LinearGradient(colors: <Color>[Color(0xFFA21CAF), Color(0xFF86198F)]),
    LinearGradient(colors: <Color>[Color(0xFF1D4ED8), Color(0xFF1E3A8A)]),
  ];

  /// The challenge card colour of the programme [id]: a stable pick from
  /// [programGradients] (the code units summed, not `hashCode`, which is
  /// not stable across runs).
  static LinearGradient programGradientFor(String id) {
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum = (sum * 31 + unit) & 0x7fffffff;
    }
    return programGradients[sum % programGradients.length];
  }

  /// DR15: AA-adjusted samples from p016–p021. Family names are existing
  /// catalog metadata; no translated title, UUID or release version mapping.
  /// See docs/design/DR15-card-visuals-ready.md for sample coordinates.
  static const LinearGradient personalProgramGradient = LinearGradient(
    colors: <Color>[Color(0xFF2F6CEE), Color(0xFF1F4CF5)],
  );

  static const Color programBadgePeach = Color(0xFFFADCC6);

  static const List<LinearGradient> challengeCardGradients = <LinearGradient>[
    personalProgramGradient,
    LinearGradient(colors: <Color>[Color(0xFF78686B), Color(0xFF6A5C5E)]),
    LinearGradient(colors: <Color>[Color(0xFF3A5477), Color(0xFF334A69)]),
    LinearGradient(colors: <Color>[Color(0xFF8238C3), Color(0xFF7231AC)]),
    LinearGradient(colors: <Color>[Color(0xFF60768D), Color(0xFF54687C)]),
    LinearGradient(colors: <Color>[Color(0xFF3E3277), Color(0xFF372C69)]),
    LinearGradient(colors: <Color>[Color(0xFF397E87), Color(0xFF326F77)]),
    LinearGradient(colors: <Color>[Color(0xFF3E78AF), Color(0xFF376A9A)]),
    LinearGradient(colors: <Color>[Color(0xFF497E72), Color(0xFF406F64)]),
    LinearGradient(colors: <Color>[Color(0xFFB15E2E), Color(0xFF9C5328)]),
  ];

  /// Unknown families keep a deterministic muted fallback. Ordinary cards
  /// never take the personalised blue simply because a UUID hashes to zero.
  static LinearGradient challengeCardGradientFor(
    String id, {
    String? familyKey,
  }) {
    final index = switch (familyKey) {
      'core-burn-14' => 1,
      'upper-body-28' => 2,
      'calisthenics-28' => 3,
      'pelvic-floor-14' => 4,
      'core-30' => 5,
      'dumbbell-30' => 6,
      'lower-body-challenge' => 7,
      'posture-28' => 8,
      'fat-loss-men-30' => 9,
      // The ordinary full-body reference is blue too, but is not the
      // personalised primary card and does not receive a badge or grid.
      'full-body-28' || 'full-body-challenge' => 7,
      _ => null,
    };
    if (index != null) return challengeCardGradients[index];
    var sum = 0;
    for (final unit in id.codeUnits) {
      sum = (sum * 31 + unit) & 0x7fffffff;
    }
    return challengeCardGradients[1 +
        sum % (challengeCardGradients.length - 1)];
  }

  /// PF4 (p012): the search level chips' hues. Beginner keeps the accent;
  /// intermediate and advanced take an amber and a red that hold 4.5:1 as
  /// text on their own 10 % tint over white, and the light variants on the
  /// dark card (`test/features/home/pf4_home_parity_test.dart`).
  static const Color levelIntermediate = Color(0xFF9A4A06);
  static const Color levelAdvanced = Color(0xFFB01B1B);
  static const Color levelIntermediateOnDark = Color(0xFFFCC560);
  static const Color levelAdvancedOnDark = Color(0xFFFCA5A5);

  /// The BMI scale's six bands, from underweight to obese class III (d064).
  /// A data scale, the same in both palettes.
  static const List<Color> bmiScale = <Color>[
    Color(0xFF3D58D6),
    Color(0xFF5A8DF9),
    Color(0xFF65CFD7),
    Color(0xFFF8D968),
    Color(0xFFF4B261),
    Color(0xFFEB5563),
  ];

  // --- Typography ----------------------------------------------------------

  /// Arabic UI family for every role but the figures. D-043: Noto Naskh
  /// Arabic (OFL), the face Android draws the reference's Arabic in (the
  /// reference's own font has no Arabic). Bundled under
  /// `frontend/assets/fonts/`, subset without Latin letters, digits and
  /// ASCII punctuation, which the Arabic theme draws in [latinFamily] as the
  /// reference does. Replaces Tajawal (D-031).
  static const String arabicFamily = 'NotoNaskhArabic';

  /// Latin family: the English theme, and the figures (`display*`) in both
  /// themes. D-043: Outfit (OFL), the reference's own face, matched glyph
  /// for glyph against the key screens. Replaces Inter (D-031). Variable;
  /// Flutter maps `fontWeight` onto its `wght` axis.
  static const String latinFamily = 'Outfit';

  // --- Type scale ------------------------------------------------------------
  // Measured from the key screens (ink width of whole strings rendered in
  // Outfit, cross-checked with cap heights; 1 px at 540 px = 0.762 dp).
  // Arabic secondary text never goes below 13 (audit §3.2).

  /// Timer and rep count: `00:11` (d120), `00:22` (d035), `×20` (d034)
  /// (`displayLarge`).
  static const double textSizeDisplay = 56;

  /// The onboarding ruler value `165.0` (d013) (`displayMedium`).
  static const double textSizeDisplayMedium = 44;

  /// Stat figures: `76.3 kg`, the streak count (d063) (`displaySmall`).
  static const double textSizeDisplaySmall = 28;

  /// Onboarding question "What's your gender?" (d002) (`headlineLarge`).
  static const double textSizeH1 = 30;

  /// Result hero "Nice, you've completed exercise!" (d056)
  /// (`headlineMedium`).
  static const double textSizeH2 = 28;

  /// Hero "Day 1" (d023), REST (d035), the workout-settings sheet title
  /// (`headlineSmall`).
  static const double textSizeH3 = 24;

  /// DR1: a tab's root title, REPORT / DISCOVER / SETTINGS / «الإعدادات»
  /// (p114, p117, p132–p134: 20.96 sp bold in Outfit and 21.2 in Naskh,
  /// re-measured at the 425 dp capture width). RP1 had 24 from 1.3.2, and
  /// `AzmTabPageHeader` drew 28.
  static const double textSizeTabTitle = 21;

  /// DR1: a theme sheet's title, «الوزن» (p116, 21.3 bold). The
  /// workout-settings sheets' «إعادة تعيين المؤقت» (p036, 23.2) keeps
  /// [textSizeH3].
  static const double textSizeSheetTitle = 21;

  /// The exercise name in the player, in capitals (d120, d121).
  static const double textSizeExerciseName = 22;

  /// Section and app-bar titles: "History", "Picks for you", "Workout
  /// Settings" (d063, d067, d079) (`titleLarge`).
  static const double textSizeH4 = 19;

  /// List item and option titles: "JUMPING JACKS" in the preview,
  /// "7 mins • 11 Workouts", "Full body" (d023, d005) (`titleMedium`).
  static const double textSizeOption = 17;

  /// The label of a pill button: "Start", "DONE", "NEXT" (d023, d034,
  /// d002).
  static const double textSizeButton = 21;

  /// A dialog title (d094 "حزمة الصوت البشري مطلوبة", measured 21.0).
  static const double textSizeDialogTitle = 21;

  /// Body copy and settings rows: "Workout Settings", "Gender", onboarding
  /// subtitles (d077, d079, d002) (`bodyLarge`).
  static const double textSizeBody = 17;

  /// Setting-row title; same as [textSizeBody].
  static const double textSizeRowTitle = 17;

  /// Card title: "Belly fat burner HIIT" (d067) (`titleSmall`).
  static const double textSizeCardTitle = 16;

  /// Secondary line: "00:20", "25 secs", "Sign in and synchronize…"
  /// (d023, d079, d077) (`bodyMedium`).
  static const double textSizeLabel = 15;

  /// Meta and stat labels: "14 min • Beginner", "Workout", "Too hard"
  /// (d067, d063, d056) (`bodySmall`); the small pill "Log" and every
  /// Material control label (`labelLarge`, `labelMedium`, bold).
  static const double textSizeCaption = 14;

  /// Bottom-bar label (d063, measured 12.6, at the 13 floor).
  static const double textSizeNavLabel = 13;

  /// Small tag pill.
  static const double textSizeTag = 13;

  /// Setting-row helper "Default" (d077, measured 12.6).
  static const double textSizeHelper = 13;

  // --- Shape ---------------------------------------------------------------
  // Corner radii fitted to the key screens' anti-aliased corners.

  /// The 7×4 challenge and workout image cards (d096, d016): 18.
  static const double workoutCardRadius = 18;

  /// Summary and stat cards (d063, d056): 12.
  static const double metricCardRadius = 12;

  /// Quit choices and small option tiles (d127): 8.
  static const double controlRadius = 8;

  /// Pills: buttons, chips, progress bars.
  static const double radiusPill = 999;

  /// Icon tiles in the settings list (d077): 8.
  static const double radiusControl = 8;

  /// Controls inside cards and the coach bubble (d096): 12.
  static const double radiusInner = 12;

  /// Option cards and the search field (d005): 10. Buttons are pills.
  static const double radiusButton = 10;

  /// Cards and rows (d063, d097 week card, d056): 12.
  static const double radiusCard = 12;

  /// Large cards: the challenge card, sheet tops (d096, d097, d044): 18.
  static const double radiusCardLarge = 18;

  /// Discover banners and tiles (d067, d068): 16.
  static const double radiusBanner = 16;

  /// Dialogs (d094, d052): 19.
  static const double radiusDialog = 19;

  // --- Component sizes (RP1) -------------------------------------------------

  /// The bottom call to action: "Start", "NEXT", "GET MY PLAN" (d023,
  /// d002, d013): 60.
  static const double buttonHeightLarge = 60;

  /// Player and dialog pills: "Pause", "DONE", the voice-pack buttons
  /// (d120, d034, d094): 55.
  static const double buttonHeight = 55;

  /// The rest screen's "+20s" and "SKIP" (d035): 51.
  static const double buttonHeightCompact = 51;

  /// The small solid pill "Log"/"Edit" (d063, d064): 38 tall, 78 wide.
  static const double buttonHeightSmall = 38;

  /// Bottom navigation bar (d063): 64 plus a 1 px hairline.
  static const double navBarHeight = 64;

  /// A settings row (d077, d079): 63.
  static const double listRowHeight = 63;

  /// The settings icon tile (d077): 32.
  static const double iconTileSize = 32;

  /// The weekly-goal and history day circle (d063, d096): 38.
  static const double dayChipSize = 38;

  /// The plan's day circle (d097): 35.
  static const double planDayChipSize = 35;

  /// The tab indicator (d096): 27 wide, 4 tall.
  static const double tabIndicatorWidth = 27;
  static const double tabIndicatorHeight = 4;

  /// The player's progress bar (d120, d121): 3.
  static const double progressBarHeight = 3;

  /// DR1 (p065 area tabs, p084 goal tabs, p057 challenge filter): the
  /// select pill is drawn 32 tall (31 measured at 425 dp) inside a 48 dp hit
  /// area, 12 apart, 17 from the label to the pill's end, with a
  /// [selectPillOutline] edge when selected.
  static const double selectPillHeight = 32;
  static const double selectPillGap = 12;
  static const double selectPillPadding = 17;

  /// DR1: the selected pill's hairline edge (p065, one device px at 476 dpi
  /// = 0.34 dp, drawn at 1 dp so it survives on a 2× screen).
  static const double selectPillOutline = 1;

  /// DR1 (p120, p036): the slider is a 2 dp track with a 5 dp-radius
  /// thumb; the switch is the compact one (`AzmSwitch`: 14 dp track,
  /// 20 dp thumb).
  static const double sliderTrackHeight = 2;
  static const double sliderThumbRadius = 5;

  /// DR1 (p036): the wheel's selected band, inset 53 dp from each side of a
  /// 425 dp sheet: 319 wide, as tall as one 62 dp item, radius 18 (RP3b
  /// drew it 43 tall and radius 12). Its width shrinks with `AzmScale`
  /// below 425 dp.
  static const double wheelBandWidth = 318;
  static const double wheelBandRadius = 18;

  /// The onboarding stepper (d002): 167 wide, 4 tall.
  static const double stepperWidth = 167;
  static const double stepperHeight = 4;

  // --- Spacing -------------------------------------------------------------
  // From Figma node `4:35`..`4:56` (`space.1`..`space.16`). The reference's
  // page margin is 16 (21 px, d063) and its card padding 16, both on this
  // scale.

  static const double spaceXs = 4;
  static const double spaceSm = 8;

  /// `space.3`, from Figma node `4:41`. Added by SD2.
  static const double spaceSmMd = 12;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;

  /// `space.12`, from Figma node `4:53`. Added by SD2.
  static const double spaceXxl = 48;

  /// `space.16`, from Figma node `4:56`. Added by SD2.
  static const double spaceHuge = 64;

  /// Minimum interactive target. Actions must survive 200% text scaling.
  static const double minTapTarget = 48;

  /// Motion is short and functional and must respect Reduce Motion; exact
  /// durations and easing are not accepted yet.
  static const Duration shortMotion = Duration(milliseconds: 150);
}
