import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/l10n/app_localizations.dart';
import '../../../../app/theme/azm_surfaces.dart';
import '../../../../app/theme/azm_tokens.dart';
import '../../../../core/ui/azm_bottom_sheet.dart';
import '../../../../core/ui/azm_buttons.dart';
import '../../application/active_workout_controller.dart';
import '../../domain/session_feedback.dart';
import 'easier_plan_offer.dart';

/// What the quit sheet resolved to: the stored [reason] (null for *skip*, a
/// dismissed sheet and *pain*), and whether *pain*'s "End and preview an
/// easier plan" was chosen. Neither the pain answer nor [easierPlan] is ever
/// stored or sent (§E.2). [action] is what the player does next (RP3): end
/// the workout, go back to it, or leave it running for later.
class QuitSheetAnswer {
  const QuitSheetAnswer({
    this.reason,
    this.easierPlan = false,
    this.action = QuitSheetAction.quit,
  });

  final SessionQuitReason? reason;
  final bool easierPlan;
  final QuitSheetAction action;
}

/// RP3 (d127, F13): the quit overlay opened from the player also offers
/// "continue" (its back arrow, a dismiss). RP3b (1.8.0 `p103`): from the
/// player a reason leaves the workout for later ([leave], the reason held
/// on the device), while *pain* and "Quit ›" end it.
enum QuitSheetAction { quit, resume, leave }

/// RFC-0004 §D.2 (WKO-18 extension) in the reference's blue quit screen
/// (d127, RP3; 1.8.0 `p103`, RP3b): "Quit", "Why are you stopping?", one
/// white-wash tile per reason and a "Quit ›" link. From the player
/// ([inWorkout]) it is the second step, after the light overlay's "Do it
/// later" (`p102`); the player has already paused the timer (F13). Its
/// arrow and a dismiss go back to the workout ([QuitSheetAction.resume]); a
/// reason leaves the workout paused for later with that reason held on the
/// device ([QuitSheetAction.leave], as 1.8.0 returns to the preview with
/// "Continue"); *pain* and "Quit ›" end it ([QuitSheetAction.quit]).
///
/// Opened once on the summary of a workout that ended abandoned on its own
/// ([ended], D-033's zero-set end), a dismiss is *skip*.
///
/// *Pain or discomfort* is never stored or sent (§E.2, Q-1): the sheet shows
/// the safety copy in place and, when [easierPlanOfferProvider] allows it for
/// [enrollmentId] (null for a free workout), FB2c's "Make the plan easier?"
/// below it. Choosing it closes the sheet like "End workout" does, so the
/// closing call is never delayed beyond the tap; the caller opens the preview
/// afterwards. On the summary the pain screen closes with "Done" and offers
/// only the preview (QA2-F12).
///
/// PF2 (`p103`): from the player it is a full-screen translucent blue
/// overlay over the ghosted player ([showGeneralDialog], the blue at
/// [quitReasonsOverlayAlpha]), not a sheet with rounded corners: the back
/// arrow at the top start, "Quit" lower down, the reasons as 75 dp tiles
/// 20 dp apart and "Quit ›" right under them. The summary's prompt stays
/// the blue sheet.
Future<QuitSheetAnswer> showQuitReasonSheet(
  BuildContext context, {
  required String? enrollmentId,
  bool ended = false,
  bool inWorkout = false,
}) async {
  if (inWorkout) {
    final answer = await showGeneralDialog<QuitSheetAnswer>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (context, _, _) => DecoratedBox(
        key: const Key('quit-reasons-overlay'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              for (final color in AzmTokens.primaryScreenGradient.colors)
                color.withValues(alpha: quitReasonsOverlayAlpha),
            ],
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: QuitReasonSheet(enrollmentId: enrollmentId, inWorkout: true),
        ),
      ),
    );
    return answer ?? const QuitSheetAnswer(action: QuitSheetAction.resume);
  }
  final answer = await showAzmBottomSheet<QuitSheetAnswer>(
    context: context,
    onPrimary: true,
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height,
      child: QuitReasonSheet(
        enrollmentId: enrollmentId,
        ended: ended,
        inWorkout: inWorkout,
      ),
    ),
  );
  return answer ??
      (inWorkout
          ? const QuitSheetAnswer(action: QuitSheetAction.resume)
          : const QuitSheetAnswer());
}

/// How much of the blue covers the player behind the reasons (`p103` shows
/// the player faintly through it). High enough that white text on the blend
/// keeps WCAG AA over the white player (D-050).
const double quitReasonsOverlayAlpha = 0.93;

class QuitReasonSheet extends ConsumerStatefulWidget {
  const QuitReasonSheet({
    required this.enrollmentId,
    this.ended = false,
    this.inWorkout = false,
    super.key,
  });

  final String? enrollmentId;

  /// The workout already ended (the summary's zero-set prompt).
  final bool ended;

  /// Opened from the running player: offers continue and leave for now.
  final bool inWorkout;

  @override
  ConsumerState<QuitReasonSheet> createState() => _QuitReasonSheetState();
}

class _QuitReasonSheetState extends ConsumerState<QuitReasonSheet> {
  /// Lives only as long as this widget: the answer is not written anywhere.
  bool _pain = false;

  /// DR8 (PAR1-Q3, D-056 Q3): the overlay shows three reasons first and
  /// the other three after "More".
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final white = theme.textTheme.bodyLarge?.copyWith(color: AzmTokens.surface);
    if (_pain) {
      final offer = ref.watch(easierPlanOfferProvider(widget.enrollmentId));
      return AzmBottomSheetScaffold(
        onInk: true,
        title: l10n.feedbackQuitPain,
        bodyKey: const Key('feedback-quit-pain-safety'),
        children: <Widget>[
          const SizedBox(height: AzmTokens.spaceSmMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.health_and_safety_outlined,
                color: AzmTokens.surface,
              ),
              const SizedBox(width: AzmTokens.spaceSmMd),
              Expanded(child: Text(l10n.feedbackPainSafety, style: white)),
            ],
          ),
          if (offer) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceLg),
            Text(
              l10n.fb2cEasierPlanOffer,
              key: const Key('fb2c-pain-easier-offer'),
              style: theme.textTheme.titleMedium?.copyWith(
                color: AzmTokens.surface,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            Text(
              l10n.fb2cEasierPlanBody,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AzmTokens.surface,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            AzmInversePillButton(
              key: const Key('fb2c-pain-easier'),
              tone: AzmInversePillTone.wash,
              label: widget.ended
                  ? l10n.ux2PainPreviewEasier
                  : l10n.fb2cPainEndAndPreview,
              onPressed: () =>
                  Navigator.of(context)
                      .pop(const QuitSheetAnswer(easierPlan: true)),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceLg),
          AzmInversePillButton(
            key: const Key('feedback-quit-pain-ok'),
            label: widget.ended ? l10n.actionDone : l10n.actionEndWorkout,
            onPressed: () => Navigator.of(context).pop(const QuitSheetAnswer()),
          ),
        ],
      );
    }

    Widget option(String key, String label, VoidCallback onTap) {
      return Padding(
        // The overlay spaces its tiles itself (PF2, p103).
        padding: EdgeInsets.only(
          bottom: widget.inWorkout ? 0 : AzmTokens.spaceMd,
        ),
        child: AzmChoiceTile(key: Key(key), label: label, onTap: onTap),
      );
    }

    Widget reason(SessionQuitReason reason) => option(
      'feedback-quit-${reason.wireName}',
      quitReasonLabel(l10n, reason),
      () => Navigator.of(context).pop(
        QuitSheetAnswer(
          reason: reason,
          action: widget.inWorkout
              ? QuitSheetAction.leave
              : QuitSheetAction.quit,
        ),
      ),
    );

    Widget link(String key, String label, QuitSheetAnswer answer) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          key: Key(key),
          style: TextButton.styleFrom(foregroundColor: AzmTokens.surface),
          onPressed: () => Navigator.of(context).pop(answer),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(label, style: white),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      );
    }

    if (widget.inWorkout) return _overlayBody(context, reason, option, link);

    final scaffold = AzmBottomSheetScaffold(
      onInk: true,
      title: widget.inWorkout ? l10n.rp3QuitTitle : l10n.feedbackQuitTitle,
      bodyKey: const Key('feedback-quit-sheet'),
      children: <Widget>[
        if (widget.inWorkout)
          Text(
            l10n.feedbackQuitTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AzmTokens.surface,
            ),
          ),
        const SizedBox(height: AzmTokens.spaceXs),
        Text(l10n.feedbackQuitSubtitle, style: white),
        const SizedBox(height: AzmTokens.spaceLg),
        // The RFC's order: the stored reasons, *pain* before *other*.
        reason(SessionQuitReason.justLooking),
        reason(SessionQuitReason.tooHard),
        reason(SessionQuitReason.dontKnowHow),
        reason(SessionQuitReason.noTime),
        option(
          'feedback-quit-pain',
          l10n.feedbackQuitPain,
          () => setState(() => _pain = true),
        ),
        reason(SessionQuitReason.other),
        link(
          'feedback-quit-skip',
          widget.inWorkout ? l10n.rp3QuitAction : l10n.feedbackSkip,
          const QuitSheetAnswer(),
        ),
      ],
    );
    // Full height in the sheet; in an unbounded host (a test, a scroll
    // view) the scaffold simply takes its own height.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[Expanded(child: scaffold)],
            )
          : scaffold,
    );
  }

  /// PF2 (`p103`, measured from `ui/p103-player-quit-after.xml`): the back
  /// arrow 8 dp in at the top; "Quit" 21 dp in, about 123 dp under the
  /// arrow on the captured phone (13 % of the height, less on a short
  /// screen); the tiles 21 dp in, 75 dp tall, 20 dp apart, starting 32 dp
  /// under the title; "Quit ›" at the end, 8 dp under the last tile.
  ///
  /// DR8: "Quit" is 24 bold (p103's 55 dp line). AZM keeps its 6 reasons
  /// (D-056 Q3) but shows the reference's three first, with "More" for
  /// *no time*, *pain* and *other* (PAR1-Q3), so "Quit ›" sits right under
  /// the third tile. RFC-0004 §D.2's question and "Optional" line move
  /// behind the (i) beside the title (D-060 Q4): the tiles and "Quit ›"
  /// already show that a reason is optional.
  Widget _overlayBody(
    BuildContext context,
    Widget Function(SessionQuitReason reason) reason,
    Widget Function(String key, String label, VoidCallback onTap) option,
    Widget Function(String key, String label, QuitSheetAnswer answer) link,
  ) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final white = theme.textTheme.bodyLarge?.copyWith(color: AzmTokens.surface);
    final tiles = <Widget>[
      // The RFC's order: the stored reasons, *pain* before *other*.
      reason(SessionQuitReason.justLooking),
      reason(SessionQuitReason.tooHard),
      reason(SessionQuitReason.dontKnowHow),
      if (_more) ...<Widget>[
        reason(SessionQuitReason.noTime),
        option(
          'feedback-quit-pain',
          l10n.feedbackQuitPain,
          () => setState(() => _pain = true),
        ),
        reason(SessionQuitReason.other),
      ],
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedHeight;
        final topGap = bounded
            ? (constraints.maxHeight * 0.134).clamp(AzmTokens.spaceMd, 123.0)
            : AzmTokens.spaceLg;
        final body = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(21, topGap, 21, AzmTokens.spaceLg),
          child: Column(
            key: const Key('feedback-quit-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.rp3QuitTitle,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AzmTokens.surface,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('feedback-quit-info'),
                    tooltip: l10n.dr8QuitInfo,
                    color: AzmTokens.surface,
                    iconSize: 20,
                    onPressed: () => _showWhy(context),
                    icon: const Icon(Icons.info_outline),
                  ),
                ],
              ),
              const SizedBox(height: 32 - _tileGap),
              for (final tile in tiles)
                Padding(
                  padding: const EdgeInsets.only(top: _tileGap),
                  child: tile,
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: <Widget>[
                    if (!_more)
                      TextButton(
                        key: const Key('feedback-quit-more'),
                        style: TextButton.styleFrom(
                          foregroundColor: AzmTokens.surface,
                        ),
                        onPressed: () => setState(() => _more = true),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(l10n.dr8QuitMore, style: white),
                            const Icon(Icons.keyboard_arrow_down),
                          ],
                        ),
                      ),
                    const Spacer(),
                    link(
                      'feedback-quit-skip',
                      l10n.rp3QuitAction,
                      const QuitSheetAnswer(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        return Column(
          mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    key: const Key('quit-reasons-back'),
                    tooltip: l10n.rp3QuitContinue,
                    color: AzmTokens.surface,
                    onPressed: () => Navigator.of(context).pop(
                      const QuitSheetAnswer(action: QuitSheetAction.resume),
                    ),
                    icon: const BackButtonIcon(),
                  ),
                ),
              ),
            ),
            if (bounded) Expanded(child: body) else body,
          ],
        );
      },
    );
  }

  /// D-060 Q4: RFC-0004 §D.2's question and its "Optional" line, behind
  /// the (i) beside "Quit".
  Future<void> _showWhy(BuildContext context) {
    final l10n = AppL10n.of(context);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('feedback-quit-info-dialog'),
        title: Text(l10n.feedbackQuitTitle),
        content: Text(l10n.feedbackQuitSubtitle),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionDone),
          ),
        ],
      ),
    );
  }

  static const double _tileGap = 20;
}

String quitReasonLabel(AppL10n l10n, SessionQuitReason reason) =>
    switch (reason) {
      SessionQuitReason.justLooking => l10n.feedbackQuitJustLooking,
      SessionQuitReason.tooHard => l10n.feedbackQuitTooHard,
      SessionQuitReason.dontKnowHow => l10n.feedbackQuitDontKnowHow,
      SessionQuitReason.noTime => l10n.feedbackQuitNoTime,
      SessionQuitReason.other => l10n.feedbackQuitOther,
    };

/// Opens the quit sheet once on the summary of a workout that ended
/// abandoned without "End workout" ([ActiveWorkout.asksQuitReason], D-033's
/// zero-set end, RFC-0004 §G.5), and shows the stored answer's follow-up:
/// the *don't know how* hint pointing at "Instructions" (WKO-15), or FB2c's
/// "Make the plan easier?" after *too hard*. After *pain*'s "End and preview
/// an easier plan" ([easierPlanAfterQuitProvider]) it opens the preview once.
/// Renders nothing otherwise.
class QuitReasonSummaryPrompt extends ConsumerStatefulWidget {
  const QuitReasonSummaryPrompt({required this.workout, super.key});

  final ActiveWorkout workout;

  @override
  ConsumerState<QuitReasonSummaryPrompt> createState() =>
      _QuitReasonSummaryPromptState();
}

class _QuitReasonSummaryPromptState
    extends ConsumerState<QuitReasonSummaryPrompt> {
  bool _opened = false;

  @override
  Widget build(BuildContext context) {
    final workout = widget.workout;
    final enrollmentId = workout.session.enrollmentId;
    if (workout.asksQuitReason && !_opened) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        // QA2-F13: read before the await; the summary may be gone when the
        // sheet closes, and the answer is still recorded.
        final controller = ref.read(activeWorkoutControllerProvider.notifier);
        final answer = await showQuitReasonSheet(
          this.context,
          enrollmentId: enrollmentId,
          ended: true,
        );
        await controller.recordQuitReason(answer.reason);
        if (answer.easierPlan && enrollmentId != null && mounted) {
          await openEasierPlanPreview(this.context, enrollmentId: enrollmentId);
        }
      });
    }
    final afterQuit = ref.read(easierPlanAfterQuitProvider);
    if (afterQuit != null && afterQuit == workout.session.clientSessionId) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (ref.read(easierPlanAfterQuitProvider) != afterQuit) return;
        ref.read(easierPlanAfterQuitProvider.notifier).state = null;
        if (enrollmentId != null) {
          await openEasierPlanPreview(this.context, enrollmentId: enrollmentId);
        }
      });
    }
    final quitReason = workout.session.feedback?.quitReason;
    if (quitReason == SessionQuitReason.tooHard) {
      return EasierPlanOfferCard(enrollmentId: enrollmentId);
    }
    if (quitReason != SessionQuitReason.dontKnowHow) {
      return const SizedBox.shrink();
    }
    return Padding(
      key: const Key('feedback-quit-dont-know-how-hint'),
      padding: const EdgeInsets.only(top: AzmTokens.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // QA2-F15: the player's instructions control is this "?" (RP3,
          // d034), and the hint names it.
          Icon(Icons.help_outline, color: context.azmSurfaces.accent),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(
            child: Text(
              AppL10n.of(context).rp3DontKnowHowHint,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
