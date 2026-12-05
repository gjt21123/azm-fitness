import 'package:flutter/material.dart';

import '../../app/theme/azm_tokens.dart';

/// Helpers for the theme's text roles (`ThemeData.textTheme`, D-031).
extension AzmTextRole on TextStyle {
  /// This role's type metrics without its colour.
  ///
  /// Every role in `AzmTheme.textTheme` carries `onSurface`. A label inside a
  /// container that colours its own text, such as a Material 3 chip
  /// (`onSurfaceVariant` unselected, `onSecondaryContainer` selected), would
  /// lose that colour if it took the role as is. This copy keeps the family,
  /// size, weight, line height, tracking and figures, and leaves the colour
  /// to the ambient `DefaultTextStyle`.
  TextStyle get withoutColor => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: fontFeatures,
  );
}

/// The reference's text roles that are not a `TextTheme` slot (D-043, RP1).
extension AzmTextRoles on TextTheme {
  /// The exercise name in the player (d120 "JUMPING JACKS", 22, bold). The
  /// reference writes Latin names in capitals: apply `toUpperCase()` to the
  /// string for Latin scripts only; Arabic has no case.
  TextStyle? get exerciseName =>
      headlineSmall?.copyWith(fontSize: AzmTokens.textSizeExerciseName);

  /// DR1: a tab's root title (p132 "DISCOVER", p117 «الإعدادات», 21, bold).
  TextStyle? get tabTitle =>
      headlineSmall?.copyWith(fontSize: AzmTokens.textSizeTabTitle);

  /// DR1: a theme sheet's title (p116 «الوزن», 21, bold).
  TextStyle? get sheetTitle =>
      headlineSmall?.copyWith(fontSize: AzmTokens.textSizeSheetTitle);

  /// The pill-button label (d023 "Start", 21, bold).
  TextStyle? get pillLabel => labelLarge?.copyWith(
    fontSize: AzmTokens.textSizeButton,
    fontWeight: FontWeight.w700,
  );
}
