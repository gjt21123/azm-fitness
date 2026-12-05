import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// Surface/Card: the theme-aware card that holds theme-coloured text.
///
/// The reference card (d063, d056, d097): flat white on the `#F8F8F8` page,
/// no shadow, radius `AzmTokens.radiusCard` (12), 16 dp padding. Its 1 px
/// edge is the card colour itself in the reference palette, so it is
/// invisible but keeps the DS1 layout; `inkElevated` with an `inkControl`
/// edge in dark (`AzmSurfaces.card`/`cardEdge`, DEF-03). The 7×4
/// challenge and sheet-sized cards pass `AzmTokens.radiusCardLarge` (18).
///
/// The card is one semantics container, so a screen reader moves through
/// it as a group. It is not tappable; a card that navigates keeps its own
/// `Material` + `InkWell`.
class AzmCard extends StatelessWidget {
  const AzmCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(AzmTokens.spaceMd),
    this.margin,
    this.radius = AzmTokens.radiusCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Semantics(
      container: true,
      child: Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: surfaces.card,
          border: Border.all(color: surfaces.cardEdge),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      ),
    );
  }
}
