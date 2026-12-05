import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// The reference's settings row (d077, d079): a flat 63 dp row on the
/// card colour, a leading glyph, a `bodyLarge` title (17, regular), an
/// optional value in the accent colour, a light chevron when the row opens
/// something, or a [trailing] control such as a switch; a 1 dp divider
/// along its bottom, inside the 16 dp side margins.
///
/// The leading glyph is the grey 24 dp icon of d079 by default; pass
/// [iconTileColor] for d077's 32 dp coloured tile (radius 8, white glyph).
/// Rows stack directly: put a group in an `AzmCard` with zero padding, or
/// straight on a white page, and drop the last divider with
/// `showDivider: false`.
///
/// The row is at least 63 dp tall, above the 48 dp tap target. When [onTap]
/// is set the row is announced as a button labelled by its title (and
/// value); otherwise it reads as text and a [trailing] control keeps its
/// own semantics.
class AzmListRow extends StatelessWidget {
  const AzmListRow({
    required this.icon,
    required this.title,
    super.key,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.iconTileColor,
    this.showDivider = true,
    this.verticalPadding = AzmTokens.spaceSm,
  });

  final IconData icon;
  final String title;

  /// A second line under the title (d077 "Default").
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconTileColor;
  final bool showDivider;

  /// Insets around the row content; the minimum height and any control's
  /// touch target still apply. Defaults preserve existing settings rows.
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final tile = iconTileColor;
    final leading = tile == null
        ? Icon(
            icon,
            size: 24,
            color: dark ? AzmTokens.mutedOnDark : AzmTokens.rowIcon,
          )
        : Container(
            width: AzmTokens.iconTileSize,
            height: AzmTokens.iconTileSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(AzmTokens.radiusControl),
            ),
            child: Icon(icon, color: AzmTokens.surface, size: 20),
          );

    return Semantics(
      button: onTap != null,
      child: Material(
        color: surfaces.card,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AzmTokens.listRowHeight,
              ),
              padding: EdgeInsets.symmetric(vertical: verticalPadding),
              decoration: showDivider
                  ? BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: surfaces.divider),
                      ),
                    )
                  : null,
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: AzmTokens.iconTileSize,
                    child: Center(child: leading),
                  ),
                  const SizedBox(width: AzmTokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(title, style: theme.textTheme.bodyLarge),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null)
                    trailing!
                  else ...<Widget>[
                    if (value != null)
                      Text(
                        value!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: surfaces.accent,
                        ),
                      ),
                    if (onTap != null) ...<Widget>[
                      const SizedBox(width: AzmTokens.spaceSm),
                      Icon(
                        Icons.chevron_right,
                        color: dark ? AzmTokens.mutedOnDark : AzmTokens.chevron,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The coloured tiles of the reference's Settings list, for
/// [AzmListRow.iconTileColor]. RP5 sampled them from 1.3.2 (d077); RP1b
/// (D-048) moved them to the 1.8.0 samples: the median of each tile in
/// `p117-settings-top`, white glyph excluded (the README's raw-PNG
/// `#67AD5B` for the workout tile). The glyphs on them are decorative: the
/// row's title names the row, so they carry no contrast requirement.
/// Category colours, not palette roles: they stay the same in both
/// palettes and both themes.
abstract final class AzmSettingsTileColors {
  /// "Workout Settings".
  static const Color workout = Color(0xFF67AD5B);

  /// "General Settings".
  static const Color general = Color(0xFF4995ED);

  /// "Voice Options (TTS)".
  static const Color voice = Color(0xFFF2A33A);

  /// "Suggest Other Features".
  static const Color suggest = Color(0xFF58C0D6);

  /// "Language Options".
  static const Color language = Color(0xFF613CB0);

  /// "Share with friends", "Rate us", "Feedback".
  static const Color neutral = Color(0xFF667C89);
}
