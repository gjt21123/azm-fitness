import 'package:flutter/material.dart';

import 'azm_palette.dart';
import 'azm_surfaces.dart';
import 'azm_tab_indicator.dart';
import 'azm_tokens.dart';

/// Builds the light and dark themes from an [AzmPalette] (the active one,
/// `azmActivePalette`, unless a test passes another).
///
/// The palette is direction-independent: nothing here encodes left or right,
/// so the same theme serves Arabic RTL and English LTR.
///
/// RP1 (D-043) rebuilt it on the design reference's measured values: the type
/// scale (`UI_CONTRACT.md` "Reference-parity tokens and components"), pill
/// buttons, flat 12 dp cards, the 64 dp bottom bar, the short tab
/// indicator, underlined fields and 19 dp dialogs. The dark theme is derived
/// from the same palette (the reference has none): its near-black page,
/// raised cards and the light accent.
///
/// The type families follow the script: Arabic in Noto Naskh Arabic, English
/// in Outfit, and the figures (`display*`) in Outfit with tabular digits in
/// both. The family depends on the active locale, which only `MaterialApp`
/// resolves. [light] and [dark] build the Arabic (default) theme, and
/// [AzmScriptTheme], installed as `MaterialApp.builder`, swaps in the
/// family of the locale that is actually showing.
class AzmTheme {
  const AzmTheme._();

  static ThemeData light({
    Locale locale = const Locale('ar'),
    AzmPalette palette = AzmPalette.active,
  }) => _build(Brightness.light, locale, palette);

  static ThemeData dark({
    Locale locale = const Locale('ar'),
    AzmPalette palette = AzmPalette.active,
  }) => _build(Brightness.dark, locale, palette);

  /// True when [locale] is drawn in the Arabic family.
  static bool isArabic(Locale locale) => locale.languageCode == 'ar';

  /// [theme] with the families of [locale], keeping every colour (including
  /// a mid-animation one while the theme mode changes).
  static ThemeData localize(ThemeData theme, Locale locale) {
    final text = textTheme(locale, theme.colorScheme.onSurface);
    return _withText(
      theme.copyWith(
        textTheme: text,
        primaryTextTheme: textTheme(locale, theme.colorScheme.onPrimary),
      ),
      text,
    );
  }

  /// The component themes that carry a text role, re-pointed at [text] so
  /// a locale swap changes their family too. Colours stay the theme's.
  static ThemeData _withText(ThemeData theme, TextTheme text) {
    final nav = theme.navigationBarTheme.labelTextStyle;
    final muted = theme.colorScheme.onSurfaceVariant;
    return theme.copyWith(
      tabBarTheme: theme.tabBarTheme.copyWith(
        labelStyle: text.titleLarge,
        unselectedLabelStyle: text.titleLarge,
      ),
      listTileTheme: theme.listTileTheme.copyWith(
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall?.copyWith(color: muted),
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) =>
              text.labelSmall?.copyWith(color: nav?.resolve(states)?.color),
        ),
      ),
      // The label colour is a state colour (DR1: blue when selected); keep
      // it when the family changes.
      chipTheme: theme.chipTheme.copyWith(
        labelStyle: text.bodyMedium?.copyWith(
          color: theme.chipTheme.labelStyle?.color,
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge,
      ),
    );
  }

  /// The reference type scale (`AzmTokens.textSize*`), each size in a fixed
  /// role, in the family [locale] reads in. Colour is [color] for every
  /// role, as `TextTheme.apply(bodyColor:, displayColor:)` would give.
  ///
  /// Arabic lines are 0.1 taller than Latin ones: Naskh's marks reach
  /// further above and below the line than Outfit's.
  static TextTheme textTheme(Locale locale, Color color) {
    final arabic = isArabic(locale);
    final family = arabic ? AzmTokens.arabicFamily : AzmTokens.latinFamily;
    // Each script draws in its own family and borrows the other's glyphs
    // through the fallback. The bundled Naskh has no Latin letters, digits
    // or ASCII punctuation (`assets/fonts/FONTS.md`), so Arabic screens draw
    // those in Outfit, as Android draws the reference's; Arabic glyphs are
    // never drawn through a fallback. English screens borrow Naskh for the
    // few Arabic words they show (the «العربية» endonym).
    final fallback = arabic
        ? const <String>[AzmTokens.latinFamily]
        : const <String>[AzmTokens.arabicFamily];

    TextStyle text(double size, FontWeight weight, double height) => TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: size,
      fontWeight: weight,
      height: arabic ? height + 0.1 : height,
      letterSpacing: 0,
      color: color,
    );

    // Timers, counters and stat figures: Outfit, tabular, in both scripts,
    // so a running timer keeps its width. (The reference draws them
    // proportional; the only visible difference is a wider "1".)
    TextStyle figures(double size) => TextStyle(
      fontFamily: AzmTokens.latinFamily,
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1.1,
      letterSpacing: 0,
      color: color,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    return TextTheme(
      displayLarge: figures(AzmTokens.textSizeDisplay),
      displayMedium: figures(AzmTokens.textSizeDisplayMedium),
      displaySmall: figures(AzmTokens.textSizeDisplaySmall),
      headlineLarge: text(AzmTokens.textSizeH1, FontWeight.w700, 1.25),
      headlineMedium: text(AzmTokens.textSizeH2, FontWeight.w700, 1.25),
      headlineSmall: text(AzmTokens.textSizeH3, FontWeight.w700, 1.25),
      titleLarge: text(AzmTokens.textSizeH4, FontWeight.w700, 1.3),
      titleMedium: text(AzmTokens.textSizeOption, FontWeight.w700, 1.35),
      titleSmall: text(AzmTokens.textSizeCardTitle, FontWeight.w700, 1.35),
      bodyLarge: text(AzmTokens.textSizeBody, FontWeight.w400, 1.4),
      bodyMedium: text(AzmTokens.textSizeLabel, FontWeight.w400, 1.4),
      bodySmall: text(AzmTokens.textSizeCaption, FontWeight.w400, 1.4),
      labelLarge: text(AzmTokens.textSizeCaption, FontWeight.w700, 1.3),
      labelMedium: text(AzmTokens.textSizeCaption, FontWeight.w700, 1.3),
      labelSmall: text(AzmTokens.textSizeNavLabel, FontWeight.w500, 1.3),
    );
  }

  static ThemeData _build(
    Brightness brightness,
    Locale locale,
    AzmPalette palette,
  ) {
    final isLight = brightness == Brightness.light;
    final surfaces = AzmSurfaces.forBrightness(brightness, palette);

    final background = isLight ? palette.page : palette.ink;
    final onBackground = isLight ? palette.textPrimary : palette.onInk;
    final outline = isLight ? palette.outline : palette.inkControl;
    final accent = surfaces.accent;

    final scheme = ColorScheme(
      brightness: brightness,
      // Light: the reference blue with white. Dark: the light accent, so
      // everything Material tints with `primary` by default (progress
      // indicators, switches, focus rings, text buttons) stays legible on
      // the dark page; the filled button keeps the blue fill through its
      // own theme below.
      primary: isLight ? palette.primary : palette.accentOnDark,
      onPrimary: isLight ? palette.onPrimary : palette.ink,
      secondary: onBackground,
      onSecondary: background,
      // Explicit, because the `ColorScheme` constructor defaults the
      // container pair to `secondary`/`onSecondary`. Material 3 labels a
      // *selected* `ChoiceChip`/`FilterChip`/`SegmentedButton` with
      // `onSecondaryContainer`, so that default made every selected chip's
      // label the background colour, 1.07:1 (DEF-02). The reference selects
      // with a blue fill and white label (d013, d005).
      secondaryContainer: palette.id == AzmPaletteId.reference
          ? palette.selectedFill
          : (isLight ? palette.surfaceVariant : palette.inkControl),
      onSecondaryContainer: palette.id == AzmPaletteId.reference
          ? palette.onSelectedFill
          : (isLight ? palette.ink : palette.onInk),
      error: isLight ? palette.danger : palette.dangerOnDark,
      onError: isLight ? palette.card : palette.ink,
      surface: background,
      onSurface: onBackground,
      outline: outline,
      outlineVariant: surfaces.divider,
      surfaceContainerLowest: surfaces.card,
      surfaceContainerLow: surfaces.card,
      surfaceContainer: surfaces.card,
      surfaceContainerHigh: surfaces.card,
      surfaceContainerHighest: surfaces.card,
      onSurfaceVariant: surfaces.mutedText,
      scrim: palette.scrim,
    );

    final textTheme = AzmTheme.textTheme(locale, onBackground);

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: AzmTheme.textTheme(locale, scheme.onPrimary),
    );

    const pill = StadiumBorder();
    const minimum = Size(AzmTokens.minTapTarget, AzmTokens.minTapTarget);

    final themed = base.copyWith(
      scaffoldBackgroundColor: background,
      // The theme-aware surface roles the screens resolve their card fills,
      // borders and secondary text through (`azm_surfaces.dart`, DEF-03).
      extensions: <ThemeExtension<dynamic>>[surfaces],
      dividerTheme: DividerThemeData(
        color: surfaces.divider,
        thickness: 1,
        space: AzmTokens.spaceLg,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: onBackground,
        elevation: 0,
        centerTitle: false,
        // No `titleTextStyle`: Material 3 already titles with `titleLarge`
        // (19, bold: d079 "Workout Settings") in the bar's own
        // `foregroundColor`. A themed style would carry a fixed colour and
        // a fixed family that `AzmScriptTheme` could not swap.
        // DEF-22: a nested `AppBar` must not tint on scroll.
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: surfaces.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        // Flat: the reference's cards have no edge and no shadow (d063).
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          side: BorderSide(color: surfaces.cardEdge),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: minimum,
          // The solid blue in both modes: white on it is 6.1:1. Pills and
          // the gradient are `AzmPrimaryButton`'s; a bare `FilledButton` is
          // the solid small pill ("Log", "Edit": d063, d064).
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          disabledBackgroundColor: palette.disabledFill,
          disabledForegroundColor: palette.onPrimary,
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: minimum,
          foregroundColor: onBackground,
          side: BorderSide(color: outline),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: minimum,
          // The reference's dialog and link actions are blue ("OK", "SET",
          // "All records": d084, d080, d063).
          foregroundColor: accent,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: onBackground),
      ),
      inputDecorationTheme: InputDecorationTheme(
        // The reference's fields are underlined (d056 weight).
        border: UnderlineInputBorder(borderSide: BorderSide(color: outline)),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: isLight ? palette.chevron : outline),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: isLight ? palette.rowIcon : palette.mutedOnDark,
        textColor: onBackground,
        // The 63 dp settings row (d077/d079) is `AzmListRow`'s; a bare
        // `ListTile` keeps Material's height so no screen moves before its
        // RP row rebuilds it.
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaces.card,
        height: AzmTokens.navBarHeight,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          // The unselected label is darker than its glyph (RP1b-D02): the
          // 1.8.0 grey is 3.5:1, a graphic only.
          return TextStyle(
            color: selected
                ? accent
                : (isLight ? palette.navInactiveLabel : palette.mutedOnDark),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? accent
                : (isLight ? palette.navInactive : palette.mutedOnDark),
            size: 24,
          );
        }),
      ),
      tabBarTheme: TabBarThemeData(
        indicator: AzmTabIndicator(color: accent),
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelColor: onBackground,
        unselectedLabelColor: surfaces.mutedText,
        overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
      // DR1 (p028, p057, p065): a select pill is the grey fill with the
      // chip grey label; selected, the blue tint inside a 1 dp blue edge
      // with a blue label, and no check mark. Drawn 32 dp tall; Material
      // pads the hit area to 48 dp. `AzmSelectPill` is the same pill for
      // the screens' own tab rows.
      chipTheme: ChipThemeData(
        backgroundColor: isLight ? palette.searchFill : surfaces.surfaceMuted,
        selectedColor: _selectedPillFill(isLight, palette, surfaces),
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BorderSide(color: accent, width: AzmTokens.selectPillOutline)
              : BorderSide.none,
        ),
        shape: pill,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceSm),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? accent
                : surfaces.chipText,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: surfaces.surfaceMuted,
          foregroundColor: surfaces.mutedText,
          selectedBackgroundColor: scheme.secondaryContainer,
          selectedForegroundColor: scheme.onSecondaryContainer,
          side: BorderSide.none,
          shape: pill,
        ),
      ),
      // DR1 (p036, p120): the compact switch's colours. On, a blue thumb
      // over a light blue track (p036 `#7D9CF6`, here the blue at 50 %);
      // off, a light thumb over the grey track (d077). `AzmSwitch` draws
      // the compact geometry; a bare `Switch` keeps Material 3's size with
      // the same colours.
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : (isLight ? palette.surfaceVariant : palette.mutedOnDark),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent.withValues(alpha: 0.5)
              : (isLight ? const Color(0xFFB1B1B1) : palette.inkControl),
        ),
        trackOutlineColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
      ),
      // DR1 (p120): the thin slider, a 2 dp track and a 5 dp-radius thumb,
      // in the classic shape (Flutter's default `year2023`); the hit area
      // stays the row's.
      sliderTheme: SliderThemeData(
        trackHeight: AzmTokens.sliderTrackHeight,
        activeTrackColor: accent,
        inactiveTrackColor: surfaces.track,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: AzmTokens.sliderThumbRadius,
          disabledThumbRadius: AzmTokens.sliderThumbRadius,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: surfaces.track,
        circularTrackColor: surfaces.track,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaces.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusDialog),
        ),
        barrierColor: palette.scrim,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaces.card,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: palette.scrim,
        dragHandleColor: palette.chevron,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AzmTokens.radiusCardLarge),
          ),
        ),
      ),
    );
    return _withText(themed, textTheme);
  }
}

/// The selected select-pill fill: the reference tint on light (p065
/// `#EAEDF7`), the accent at 16 % over the card in dark.
Color _selectedPillFill(
  bool isLight,
  AzmPalette palette,
  AzmSurfaces surfaces,
) => isLight
    ? palette.tabSelectedFill
    : Color.alphaBlend(surfaces.accent.withValues(alpha: 0.16), surfaces.card);

/// Re-applies the type families of the locale `MaterialApp` resolved.
///
/// Install it as `MaterialApp.builder`. The locale can come from the user's
/// choice or from the device, and only `MaterialApp` knows which one won, so
/// the swap has to happen below it.
class AzmScriptTheme extends StatelessWidget {
  const AzmScriptTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context);
    return Theme(
      data: AzmTheme.localize(Theme.of(context), locale),
      child: child,
    );
  }
}
