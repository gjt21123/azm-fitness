import 'package:flutter/widgets.dart';

/// The width rule (D-060 Q2, DR1): the reference's dp values were measured
/// on a 425 dp wide phone (1264 px at density 476), the owner's own. They
/// apply **unscaled** at 425 dp and above, and shrink on a narrower screen by
/// `width / 425`. Nothing ever grows above the reference value.
///
/// Use it for fixed geometry copied from a capture: a thumbnail, a media
/// slot, a card or banner width, a wheel band. Do not use it for:
/// - type sizes: they stay at the reference's sp, like the design reference on
///   a narrow phone, and the 13 sp floor holds;
/// - tap targets: [AzmScale.dp] never takes a hit area below 48 dp when the
///   caller passes `floor: AzmScale.minTapTarget`;
/// - margins on the 4 dp spacing scale and hairlines.
///
/// `docs/design/UI_CONTRACT.md` "The width rule" records it.
@immutable
class AzmScale {
  const AzmScale._(this.factor);

  /// The scale for a screen [width] dp wide: `min(1, width / 425)`.
  factory AzmScale.forWidth(double width) {
    if (width.isNaN || width <= 0) return const AzmScale._(1);
    final factor = width / referenceWidth;
    return AzmScale._(factor >= 1 ? 1 : factor);
  }

  /// The scale of the screen [context] lays out on. It depends on the
  /// screen width only, so a rebuild happens when the width changes.
  factory AzmScale.of(BuildContext context) =>
      AzmScale.forWidth(MediaQuery.sizeOf(context).width);

  /// The capture width of the 1.8.0 reference pack, in dp.
  static const double referenceWidth = 425;

  /// The smallest hit area, for [dp]'s `floor`.
  static const double minTapTarget = 48;

  /// `width / 425`, at most 1.
  final double factor;

  /// The reference value [referenceDp] on this screen, never below [floor].
  double dp(double referenceDp, {double floor = 0}) {
    final value = referenceDp * factor;
    return value < floor ? floor : value;
  }

  @override
  bool operator ==(Object other) => other is AzmScale && other.factor == factor;

  @override
  int get hashCode => factor.hashCode;

  @override
  String toString() => 'AzmScale(${factor.toStringAsFixed(3)})';
}

/// Shorthand: `context.azmDp(91)` is `AzmScale.of(context).dp(91)`.
extension AzmScaleContext on BuildContext {
  AzmScale get azmScale => AzmScale.of(this);

  double azmDp(double referenceDp, {double floor = 0}) =>
      AzmScale.of(this).dp(referenceDp, floor: floor);
}
