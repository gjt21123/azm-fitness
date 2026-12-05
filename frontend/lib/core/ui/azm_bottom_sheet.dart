import 'package:flutter/material.dart';

import '../../app/theme/azm_tokens.dart';
import 'azm_text.dart';

/// Opens a modal bottom sheet in one of the app's sheet styles.
///
/// Theme sheets ([onInk] false) are the reference's information sheet
/// (d044): the card colour, an 18 dp top radius from the theme, no drag
/// handle, the 60 % scrim. Ink sheets ([onInk] true) sit on the workout
/// player: `AzmTokens.ink`, the same radius, and they may take the full
/// height. [onPrimary] draws the reference's blue quit overlay (d127): the
/// top-to-bottom blue gradient, full height, white content; build its
/// choices with `AzmChoiceTile`. Build the content with
/// [AzmBottomSheetScaffold]. [useRootNavigator] opens the sheet over the
/// whole app, bottom bar included, with the scrim over both (PF5, p116).
/// [tall] lets a theme sheet grow past half the screen to fit its content
/// (PF2, p109's two-ruler BMI sheet).
Future<T?> showAzmBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool onInk = false,
  bool onPrimary = false,
  bool useRootNavigator = false,
  bool tall = false,
}) {
  const top = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(AzmTokens.radiusCardLarge),
    ),
  );
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: onInk || onPrimary || tall,
    showDragHandle: false,
    backgroundColor: onPrimary
        ? Colors.transparent
        : (onInk ? AzmTokens.ink : null),
    shape: onInk || onPrimary ? top : null,
    clipBehavior: onPrimary ? Clip.antiAlias : null,
    builder: onPrimary
        ? (context) => DecoratedBox(
            decoration: const BoxDecoration(
              gradient: AzmTokens.primaryScreenGradient,
            ),
            child: builder(context),
          )
        : builder,
  );
}

/// The content of a bottom sheet: a header title, then [children], inside
/// the safe area and scrollable, so a long body at 200 % text scaling
/// scrolls instead of overflowing.
///
/// The title is a semantics header. [onInk] (also right for a blue
/// `onPrimary` sheet) matches the sheet: `headlineLarge` (30) in white on
/// the dark or blue fill (d127 "خروج"), otherwise the 21 sp bold
/// `sheetTitle` (p116 «الوزن», DR1; it was `titleLarge` 19) in the theme
/// colour.
class AzmBottomSheetScaffold extends StatelessWidget {
  const AzmBottomSheetScaffold({
    required this.title,
    required this.children,
    super.key,
    this.onInk = false,
    this.bodyKey,
  });

  final String title;
  final List<Widget> children;
  final bool onInk;

  /// Key of the content column, for tests that look for the open sheet.
  final Key? bodyKey;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AzmTokens.spaceMd),
        child: Column(
          key: bodyKey,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                title,
                style: onInk
                    ? text.headlineLarge?.copyWith(color: AzmTokens.surface)
                    : text.sheetTitle,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            // Content on the dark or blue fill is white unless it says
            // otherwise; the theme's text colour is black.
            if (onInk)
              DefaultTextStyle.merge(
                style: const TextStyle(color: AzmTokens.surface),
                child: IconTheme.merge(
                  data: const IconThemeData(color: AzmTokens.surface),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children,
                  ),
                ),
              )
            else
              ...children,
          ],
        ),
      ),
    );
  }
}

/// One choice on a blue surface (d127's quit reasons): a 75 dp white-wash
/// tile, radius 8, with a `titleMedium` white label at the start. A
/// labelled button for screen readers.
class AzmChoiceTile extends StatelessWidget {
  const AzmChoiceTile({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AzmTokens.controlRadius);
    return Semantics(
      button: true,
      child: Material(
        color: AzmTokens.onPrimaryWash,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 75),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AzmTokens.spaceLg,
                vertical: AzmTokens.spaceSmMd,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: AzmTokens.surface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
