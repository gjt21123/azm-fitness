import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/l10n/app_localizations.dart';
import '../../../../app/theme/azm_scale.dart';
import '../../../../app/theme/azm_surfaces.dart';
import '../../../../app/theme/azm_tokens.dart';
import '../../../../core/ui/azm_buttons.dart';

/// What the first quit step (1.8.0 `p102`) resolved to.
enum QuitOverlayChoice {
  /// "Continue workout", or the overlay was dismissed (Back).
  resume,

  /// "Restart this workout": the same session from its first set.
  restart,

  /// "Do it later": on to the blue "Quit" screen with the reasons (`p103`).
  later,
}

/// RP3b, step 1 of the 1.8.0 quit (`p102`): a light wash over the paused
/// player with the arm disc, "N exercises done!", "You're doing great! Keep
/// going!", the gradient "Continue workout", the grey "Restart this
/// workout" and the underlined "Do it later" link. The player has already
/// paused the timer (F13). Back or a dismiss is "Continue".
///
/// The wash is AZM's light card colour tinted with `primaryTint` (sampled
/// `#F0F3FE` in 1.8.0); the dark theme uses its own card colour.
Future<QuitOverlayChoice> showQuitOverlay(
  BuildContext context, {
  required int exercisesDone,
}) async {
  final surfaces = context.azmSurfaces;
  final light = Theme.of(context).brightness == Brightness.light;
  final wash = light
      ? Color.lerp(surfaces.card, AzmTokens.primaryTint, 0.25)!
      : surfaces.card;
  final choice = await showGeneralDialog<QuitOverlayChoice>(
    context: context,
    barrierDismissible: false,
    barrierColor: wash.withValues(alpha: 0.94),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => _QuitOverlay(exercisesDone: exercisesDone),
  );
  return choice ?? QuitOverlayChoice.resume;
}

class _QuitOverlay extends StatelessWidget {
  const _QuitOverlay({required this.exercisesDone});

  final int exercisesDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    void close(QuitOverlayChoice choice) => Navigator.of(context).pop(choice);
    // DR8 (p102): the reference's grey-blue Restart fill (sampled #E2E6F1).
    final restartFill = theme.brightness == Brightness.light
        ? AzmTokens.quitRestartFill
        : surfaces.surfaceMuted;
    final done = l10n.rp3bQuitDone(exercisesDone);
    final headlineSize = theme.textTheme.headlineLarge!.fontSize!;
    final headlineScale =
        MediaQuery.textScalerOf(context).scale(headlineSize) / headlineSize;
    // p102 reserves space below the actions even with no system inset.
    // SafeArea supplies the system part of that reserve.
    final footerReserve = context.azmDp(40);
    final footerPadding = math.max(
      13.0,
      footerReserve - MediaQuery.paddingOf(context).bottom,
    );

    // Align the Later action center with p102 while keeping its full hit area.
    const laterOffset = 6.7;

    double topSpacer(double availableHeight) {
      // The 920 dp reference canvas puts the disc 289 dp from the top,
      // including 24 dp outer padding. SafeArea contributes to the footer.
      final heightDelta = availableHeight + footerReserve - footerPadding - 920;
      final referenceSpacer = 265 + heightDelta * (221 / 297);
      // Reserve the remaining space for the content as the text grows.
      final roomAboveContent = availableHeight - 580 * headlineScale;
      return math.max(16.0, math.min(referenceSpacer, roomAboveContent));
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close(QuitOverlayChoice.resume);
      },
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  // p102: the text and the pills are 26 dp from the edges.
                  padding: EdgeInsets.fromLTRB(
                    26,
                    24,
                    26,
                    footerPadding - laterOffset,
                  ),
                  child: Column(
                    key: const Key('quit-overlay'),
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Column(
                        children: <Widget>[
                          SizedBox(height: topSpacer(constraints.maxHeight)),
                          // p102: a 92 dp white disc with a 6 dp light ring.
                          Container(
                            key: const Key('quit-overlay-disc'),
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              color: surfaces.card,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: surfaces.divider,
                                width: 6,
                              ),
                            ),
                            child: Icon(
                              Icons.fitness_center,
                              size: 40,
                              color: surfaces.accent,
                            ),
                          ),
                          const SizedBox(height: 13),
                          // DR8 (p102): the count in blue, the rest of the
                          // line in the body colour, 17 regular.
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 36),
                            child: _DoneLine(
                              key: const Key('quit-overlay-done'),
                              text: done,
                              count: exercisesDone,
                            ),
                          ),
                          const SizedBox(height: 25),
                          Semantics(
                            header: true,
                            child: Text(
                              // DR8 (PAR2): praise only once something is
                              // done; at 0 a neutral line.
                              exercisesDone == 0
                                  ? l10n.dr8QuitStartHeadline
                                  : l10n.rp3bQuitMotivate,
                              key: const Key('quit-overlay-headline'),
                              textAlign: TextAlign.center,
                              // DR8: p102 measures about 30 sp at 425 dp
                              // (PAR2's "22" was a 360 px reading).
                              style: theme.textTheme.headlineLarge,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const SizedBox(height: 32),
                          AzmPrimaryButton(
                            key: const Key('quit-continue'),
                            label: l10n.rp3bQuitContinue,
                            minHeight: 64,
                            onPressed: () => close(QuitOverlayChoice.resume),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            key: const Key('quit-restart'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 64),
                              backgroundColor: restartFill,
                              foregroundColor: theme.colorScheme.onSurface,
                              shape: const StadiumBorder(),
                              textStyle: theme.textTheme.bodyLarge,
                            ),
                            onPressed: () => close(QuitOverlayChoice.restart),
                            child: Text(
                              l10n.pi2bQuitRestartExercise,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 16 + laterOffset),
                          Center(
                            child: TextButton(
                              key: const Key('quit-later'),
                              style: TextButton.styleFrom(
                                foregroundColor: theme.colorScheme.onSurface,
                                minimumSize: const Size(
                                  AzmTokens.minTapTarget,
                                  AzmTokens.minTapTarget,
                                ),
                              ),
                              onPressed: () => close(QuitOverlayChoice.later),
                              child: Text(
                                l10n.rp3bQuitLater,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// p102's "1 exercises done!": the figure in the accent blue when the line
/// carries it, the rest in the body colour.
class _DoneLine extends StatelessWidget {
  const _DoneLine({required this.text, required this.count, super.key});

  final String text;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = context.azmSurfaces.accent;
    final base = theme.textTheme.bodyLarge?.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final figure = '$count';
    final at = count > 0 ? text.indexOf(figure) : -1;
    if (at < 0) {
      return Text(
        text,
        textAlign: TextAlign.center,
        style: base?.copyWith(color: accent),
      );
    }
    return Text.rich(
      TextSpan(
        style: base,
        children: <InlineSpan>[
          TextSpan(text: text.substring(0, at)),
          TextSpan(
            text: figure,
            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: text.substring(at + figure.length)),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}
