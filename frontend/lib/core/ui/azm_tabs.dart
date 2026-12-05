import 'package:flutter/material.dart';

import '../../app/theme/azm_tokens.dart';

export '../../app/theme/azm_tab_indicator.dart' show AzmTabIndicator;

/// The reference's level tabs (d096 مبتدئ / متوسط / متقدم): labels packed
/// at the reading start, 24 dp apart, `titleLarge` (19, bold), the
/// selected one in the text colour and the others grey, with the short
/// 27 × 4 accent bar under the start of the selected label and no divider.
/// All of it comes from the theme's `tabBarTheme`; this widget only fixes
/// the scrollable, start-aligned layout the reference uses.
///
/// Give it a [controller] or put it under a `DefaultTabController`, like
/// any `TabBar`. Each tab is a selectable tab for screen readers.
class AzmTopTabs extends StatelessWidget implements PreferredSizeWidget {
  const AzmTopTabs({required this.labels, super.key, this.controller});

  final List<String> labels;
  final TabController? controller;

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context) {
    return TabBar(
      controller: controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: EdgeInsets.zero,
      labelPadding: const EdgeInsetsDirectional.only(end: AzmTokens.spaceLg),
      tabs: <Widget>[for (final label in labels) Tab(text: label)],
    );
  }
}
