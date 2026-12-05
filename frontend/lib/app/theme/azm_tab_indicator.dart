import 'package:flutter/widgets.dart';

import 'azm_tokens.dart';

/// The reference's tab indicator (d096 مبتدئ/متوسط/متقدم): a short rounded
/// bar, 27 × 4, under the start edge of the selected label, not the full
/// tab width.
///
/// Use with `TabBar(indicatorSize: TabBarIndicatorSize.label)`, which the
/// theme sets, so the rect it paints in is the label's own box. The bar sits
/// at the label's start in the reading direction: left in English, right in
/// Arabic. (The reference leaves its Arabic layout unmirrored; AZM mirrors
/// it, as every other row does.)
class AzmTabIndicator extends Decoration {
  const AzmTabIndicator({
    required this.color,
    this.width = AzmTokens.tabIndicatorWidth,
    this.height = AzmTokens.tabIndicatorHeight,
  });

  final Color color;
  final double width;
  final double height;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _AzmTabIndicatorPainter(this, onChanged);
}

class _AzmTabIndicatorPainter extends BoxPainter {
  _AzmTabIndicatorPainter(this.decoration, super.onChanged);

  final AzmTabIndicator decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final width = decoration.width < size.width ? decoration.width : size.width;
    final rtl = configuration.textDirection == TextDirection.rtl;
    final left = rtl ? offset.dx + size.width - width : offset.dx;
    final rect = Rect.fromLTWH(
      left,
      offset.dy + size.height - decoration.height,
      width,
      decoration.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(decoration.height / 2)),
      Paint()..color = decoration.color,
    );
  }
}
