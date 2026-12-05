import 'package:flutter/painting.dart';

/// The dark "photo" surfaces of Discover, sampled from the 1.8.0 captures
/// (RP4b, D-048; additive). AZM has no workout photography (D-046), so its
/// own exercise figures sit on these fills where the reference shows a photo.
/// Kept outside the palette switch like `AzmSettingsTileColors` (RP5-D08);
/// move them into `AzmReferencePalette` if they should switch with it.
/// White text on every stop is at least 5.5:1 (WCAG AA).
abstract final class AzmDiscoverColors {
  /// "Body focus" tiles (p091 `#3F4660` top left → `#2A2D3C` bottom right).
  static const LinearGradient bodyFocus = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF3F4660), Color(0xFF2A2D3C)],
  );

  /// The area page header and the photo banners and cards (p092 `#363B51`
  /// → `#272B37`).
  static const LinearGradient photo = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF363B51), Color(0xFF272B37)],
  );

  /// The "all free workouts" banner (p087 grey photo, `#616473` → `#49535F`).
  static const LinearGradient collection = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[Color(0xFF616473), Color(0xFF49535F)],
  );

  /// The figure drawn in a photo slot, white over the dark fills.
  static const Color figure = Color(0x8CFFFFFF);
}
