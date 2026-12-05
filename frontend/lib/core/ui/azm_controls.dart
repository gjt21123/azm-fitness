import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// DR1: the reference's select pill (p065 area tabs, p084 goal tabs, p057
/// challenge filter, p028 replace filter).
///
/// Drawn [AzmTokens.selectPillHeight] (32) tall inside a 48 dp hit area,
/// 17 dp from the label to each end. Unselected: the grey fill with the
/// chip grey label. Selected: the blue tint inside a 1 dp blue edge with a
/// bold blue label. The label is `bodyLarge` (17, p065 measured 16.9
/// regular and 16.7 bold at 425 dp); pass [dense] for the 15 sp filter row
/// (p057). At 200 % text the pill grows with its label.
///
/// One button for screen readers, with its selected state. Put a row of
/// them [AzmTokens.selectPillGap] apart. The pills' private versions on
/// Home, search and the challenge list adopt it in DR4 and DR5.
class AzmSelectPill extends StatelessWidget {
  const AzmSelectPill({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
    this.dense = false,
  });

  final String label;
  final bool selected;

  /// Null disables the pill.
  final VoidCallback? onTap;

  /// The 15 sp label of the challenge filter row (p057).
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final light = theme.brightness == Brightness.light;
    final fill = selected
        ? (light
              ? AzmTokens.tabSelectedFill
              : Color.alphaBlend(
                  surfaces.accent.withValues(alpha: 0.16),
                  surfaces.card,
                ))
        : (light ? AzmTokens.searchFill : surfaces.surfaceMuted);
    final shape = StadiumBorder(
      side: selected
          ? BorderSide(
              color: surfaces.accent,
              width: AzmTokens.selectPillOutline,
            )
          : BorderSide.none,
    );
    final base = dense ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge;
    final style = base?.copyWith(
      color: selected ? surfaces.accent : surfaces.chipText,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AzmTokens.minTapTarget,
            minWidth: AzmTokens.minTapTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: fill, shape: shape),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AzmTokens.selectPillHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AzmTokens.selectPillPadding,
                    vertical: 2,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      style: style,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// DR1: the reference's compact switch (p036 «تفعيل الراحة», p120, p134
/// "Sync to Health Connect"): a 14 dp track and a 20 dp thumb that sits
/// over the track's ends, about 36 × 20 dp drawn, inside a 48 dp hit area.
/// The colours are the theme's `switchTheme` (blue thumb on a light blue
/// track when on, light thumb on grey when off).
///
/// Material 3's switch (52 × 32) has fixed geometry; the reference's is the
/// Material 2 one, so this draws a `Switch` under a local Material 2 theme
/// with the app's switch colours. Semantics are `Switch`'s own (a toggle
/// with its state).
class AzmSwitch extends StatelessWidget {
  const AzmSwitch({
    required this.value,
    required this.onChanged,
    super.key,
    this.switchKey,
  });

  final bool value;

  /// The key of the inner `Switch`, so a test can find and read it as one.
  final Key? switchKey;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: ThemeData(
        useMaterial3: false,
        colorScheme: theme.colorScheme,
        switchTheme: theme.switchTheme,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Switch(
        key: switchKey,
        value: value,
        onChanged: onChanged,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
    );
  }
}
