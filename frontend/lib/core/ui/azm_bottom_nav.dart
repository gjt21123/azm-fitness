import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// One destination of [AzmBottomNavBar].
class AzmNavItem {
  const AzmNavItem({
    required this.icon,
    required this.label,
    this.selectedIcon,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

/// The reference's bottom bar (d063, d067, d077, d096): four tabs on the
/// card colour, 64 dp under a 1 px hairline, a 24 dp glyph over a 13 dp
/// label, no selection pill. The selected glyph and label are the accent
/// blue; the others the bar's grey (`AzmTokens.navInactive` glyph, the
/// darker `AzmTokens.navInactiveLabel` label for AA). Colours,
/// height and label style come from the theme's `navigationBarTheme`.
///
/// Built on `NavigationBar`, so each destination is a labelled, selectable
/// tab for screen readers and the order follows the reading direction.
/// The reference uses filled glyphs for every tab (a stopwatch, a compass,
/// a bar chart, a person); pick Material icons, never its image files.
class AzmBottomNavBar extends StatelessWidget {
  const AzmBottomNavBar({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<AzmNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: dark ? context.azmSurfaces.divider : AzmTokens.hairline,
          ),
        ),
      ),
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: <NavigationDestination>[
          for (final item in items)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon ?? item.icon),
              label: item.label,
            ),
        ],
      ),
    );
  }
}
