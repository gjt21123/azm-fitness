import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';
import 'azm_text.dart';

/// The height of the bottom call to action ("Start", "NEXT", "GET MY
/// PLAN": d023, d002, d013): 60 dp.
const double azmProminentButtonHeight = AzmTokens.buttonHeightLarge;

/// The gradient pill (d120 "Pause", d034 "DONE", d023 "Start", d094
/// download): white label, `AzmTokens.textSizeButton` bold, on the
/// left-to-right blue gradient. Disabled, it is the flat grey pill of d002
/// with its white label.
///
/// [minHeight] is a floor, not a fixed height: at 200 % text scaling the
/// label grows the button instead of being clipped. It never goes below
/// `AzmTokens.minTapTarget`; the default is the 55 dp player/dialog pill,
/// [azmProminentButtonHeight] the 60 dp bottom CTA. [expand] stretches the
/// button to the width it is given. The semantics (a labelled,
/// enabled-or-disabled button with a tap action) are `FilledButton`'s own.
///
/// [solid] (DR1, D-060 Q3) is the sheet confirm: the solid blue
/// `AzmTokens.action` (white label 6.3:1) instead of the gradient, as on
/// the reference's sound, rest and mode sheets (p120, p036, p095). Use it
/// for the confirm at the foot of a bottom sheet; the page CTAs keep the
/// gradient.
class AzmPrimaryButton extends StatelessWidget {
  const AzmPrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.minHeight = AzmTokens.buttonHeight,
    this.expand = true,
    this.solid = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final double minHeight;
  final bool expand;

  /// The solid blue sheet confirm instead of the gradient.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      minimumSize: Size(AzmTokens.minTapTarget, _floor(minHeight)),
      textStyle: _pillLabel(context),
      padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceLg),
      // The gradient is painted under the label; the solid fill would
      // cover it.
      backgroundColor: Colors.transparent,
      backgroundBuilder: (context, states, child) => DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: states.contains(WidgetState.disabled)
              ? AzmTokens.disabled
              : (solid ? AzmTokens.action : null),
          gradient: states.contains(WidgetState.disabled) || solid
              ? null
              : AzmTokens.primaryGradient,
        ),
        child: child,
      ),
    );
    final button = icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: Text(label))
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: Text(label),
          );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// The outlined pill under a primary one (d094 "switch to device TTS"): a
/// 1 dp `AzmTokens.outline` edge, the theme's text colour, the pill label
/// at medium weight. Same sizing rules as [AzmPrimaryButton].
class AzmSecondaryButton extends StatelessWidget {
  const AzmSecondaryButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.minHeight = AzmTokens.buttonHeight,
    this.expand = true,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final double minHeight;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(
      minimumSize: Size(AzmTokens.minTapTarget, _floor(minHeight)),
      textStyle: _pillLabel(context)?.copyWith(fontWeight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceLg),
    );
    final button = icon == null
        ? OutlinedButton(onPressed: onPressed, style: style, child: Text(label))
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: Text(label),
          );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// The pills that sit on a blue surface (the rest screen d035, the 7×4
/// challenge card d096): [AzmInversePillTone.solid] is the white pill with
/// a blue label ("SKIP", "ابدأ"), [AzmInversePillTone.wash] the white wash
/// with a white label ("+20s"). Same sizing rules as [AzmPrimaryButton];
/// the default is the rest screen's 51 dp.
enum AzmInversePillTone { solid, wash }

class AzmInversePillButton extends StatelessWidget {
  const AzmInversePillButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.tone = AzmInversePillTone.solid,
    this.icon,
    this.minHeight = AzmTokens.buttonHeightCompact,
    this.expand = true,
    this.iconAtEnd = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final AzmInversePillTone tone;
  final IconData? icon;
  final double minHeight;
  final bool expand;

  /// PF4 (p002 "Start day 1 ➜"): [icon] after the label instead of before.
  final bool iconAtEnd;

  @override
  Widget build(BuildContext context) {
    final solid = tone == AzmInversePillTone.solid;
    final style = FilledButton.styleFrom(
      minimumSize: Size(AzmTokens.minTapTarget, _floor(minHeight)),
      textStyle: _pillLabel(context),
      padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceLg),
      backgroundColor: solid ? AzmTokens.surface : AzmTokens.onPrimaryWash,
      foregroundColor: solid ? AzmTokens.action : AzmTokens.surface,
      disabledBackgroundColor: AzmTokens.onPrimaryWash,
      disabledForegroundColor: AzmTokens.surface.withValues(alpha: 0.6),
    );
    final button = icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: Text(label))
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            iconAlignment: iconAtEnd ? IconAlignment.end : IconAlignment.start,
            label: Text(label),
          );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// The small solid pill beside a section title (d063 "Log", d064 "Edit"):
/// drawn 38 dp tall inside a 48 dp tap target, at least 78 dp wide,
/// `labelMedium` (14, bold) in white on the solid blue.
class AzmSmallPillButton extends StatelessWidget {
  const AzmSmallPillButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        // Drawn 38 dp tall; Material pads the target to 48 dp.
        minimumSize: const Size(78, AzmTokens.buttonHeightSmall),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: Theme.of(context).textTheme.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
      ),
      child: Text(label),
    );
  }
}

/// The player's text actions under the main pill (d034 "Previous" /
/// "Skip"): `bodyLarge` with a leading glyph, the theme's secondary colour,
/// the lighter disabled grey when [onPressed] is null.
class AzmTextAction extends StatelessWidget {
  const AzmTextAction({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
  });

  final String label;

  /// Null disables the action.
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final muted = context.azmSurfaces.mutedText;
    final style = TextButton.styleFrom(
      foregroundColor: muted,
      disabledForegroundColor: AzmTokens.textDisabled,
      textStyle: Theme.of(context).textTheme.bodyLarge,
      iconSize: 22,
    );
    return icon == null
        ? TextButton(onPressed: onPressed, style: style, child: Text(label))
        : TextButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon),
            label: Text(label),
          );
  }
}

TextStyle? _pillLabel(BuildContext context) =>
    Theme.of(context).textTheme.pillLabel;

double _floor(double height) =>
    height < AzmTokens.minTapTarget ? AzmTokens.minTapTarget : height;
