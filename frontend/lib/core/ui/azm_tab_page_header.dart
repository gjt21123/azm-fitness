import 'package:flutter/material.dart';

import '../../app/theme/azm_tokens.dart';
import 'azm_text.dart';

/// The title bar of a tab's root page (p132 "DISCOVER", p133 "REPORT",
/// p117 «الإعدادات»; RP4, additive): no app bar, the title 21 sp bold
/// (`AzmTokens.textSizeTabTitle`, DR1; it was `headlineMedium` 28) at the
/// reading start, 16 dp in, in a 56 dp row, with an optional 48 dp action
/// at the end (p132's search and history glyphs). The title is a semantics
/// header.
class AzmTabPageHeader extends StatelessWidget {
  const AzmTabPageHeader({required this.title, super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AzmTokens.spaceMd,
          end: AzmTokens.spaceXs,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: Theme.of(context).textTheme.tabTitle),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// A section title with an optional trailing control (d063 "History" +
/// "All records", "Weight" + "Log"; d067 "Picks for you"; RP4, additive):
/// `titleLarge` (19, bold) at the reading start, [padding] in from the
/// edge. The title is a semantics header.
///
/// DR4 (DR10b-F02): [fontSize] overrides the size only (p072's "Weekly
/// summary" measures 21 at 425 dp); weight and colour stay `titleLarge`'s.
class AzmSectionHeader extends StatelessWidget {
  const AzmSectionHeader({
    required this.title,
    super.key,
    this.trailing,
    this.padding = const EdgeInsetsDirectional.fromSTEB(20, 24, 16, 8),
    this.fontSize,
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  /// Null keeps `titleLarge`'s 19.
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontSize: fontSize),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
