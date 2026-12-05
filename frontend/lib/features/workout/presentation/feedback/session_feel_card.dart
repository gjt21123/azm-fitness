import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/l10n/app_localizations.dart';
import '../../../../app/theme/azm_surfaces.dart';
import '../../../../app/theme/azm_tokens.dart';
import '../../../../core/ui/azm_card.dart';
import '../../application/active_workout_controller.dart';
import '../../domain/session_feedback.dart';

/// RFC-0004 §D.1 in the reference's "How do you feel" card (RP3: d056,
/// d059): a white card, the title, then three 60 dp faces with their labels
/// — the chosen face filled yellow (`AzmTokens.rating`) with a bold label,
/// the others grey. PF2 (1.8.0 `p107`): the order runs too easy, just
/// right, too hard from the reading start (the Arabic capture has "too
/// easy" at the right), and an unanswered card says what the answer is for
/// under the title.
///
/// Shown at once, with no wait for the sync; the answer is silent while it
/// is pending and a write error is never shown.
///
/// States: unanswered ("Just right" shown chosen, RP3b, with "Skip"),
/// answered (selected, changeable, thanks line), skipped (collapsed). Not built for an abandoned session, one the server
/// closed, or one closed at the 24-hour cap ([ActiveWorkout.asksFeel]).
class SessionFeelCard extends ConsumerWidget {
  const SessionFeelCard({required this.workout, super.key});

  final ActiveWorkout workout;

  /// `p107`, start to end.
  static const List<SessionFeel> order = <SessionFeel>[
    SessionFeel.tooEasy,
    SessionFeel.justRight,
    SessionFeel.tooHard,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!workout.asksFeel || workout.session.feelSkipped) {
      return const SizedBox.shrink();
    }
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final answered = workout.session.feedback?.feel;
    // RP3b (1.8.0 `p107`): "Just right" is shown chosen until the user picks
    // another face; the summary's Next records it ([defaultFeel]).
    final selected = answered ?? defaultFeel;

    return AzmCard(
      key: const Key('feedback-feel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              l10n.feedbackFeelTitle,
              style: theme.textTheme.titleLarge,
            ),
          ),
          if (answered == null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              l10n.pf2FeelSubtitle,
              key: const Key('feedback-feel-subtitle'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final feel in order)
                Expanded(
                  child: _FeelOption(
                    key: Key('feedback-feel-${feel.wireName}'),
                    label: feelLabel(l10n, feel),
                    icon: _iconFor(feel),
                    selected: selected == feel,
                    onTap: () => controller.rateFeel(feel),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          if (answered != null)
            Text(
              l10n.feedbackFeelThanks,
              key: const Key('feedback-feel-thanks'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            )
          else
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                key: const Key('feedback-feel-skip'),
                onPressed: controller.skipFeel,
                child: Text(l10n.feedbackSkip),
              ),
            ),
        ],
      ),
    );
  }

  /// The face shown chosen before the user answers (1.8.0 `p107`).
  static const SessionFeel defaultFeel = SessionFeel.justRight;

  static IconData _iconFor(SessionFeel feel) => switch (feel) {
    SessionFeel.tooHard => Icons.sentiment_very_dissatisfied,
    SessionFeel.justRight => Icons.sentiment_satisfied_alt,
    SessionFeel.tooEasy => Icons.sentiment_very_satisfied,
  };
}

/// The label of [feel], shared with the tests and the history later.
String feelLabel(AppL10n l10n, SessionFeel feel) => switch (feel) {
  SessionFeel.tooEasy => l10n.feedbackFeelTooEasy,
  SessionFeel.justRight => l10n.feedbackFeelJustRight,
  SessionFeel.tooHard => l10n.feedbackFeelTooHard,
};

/// One answer (d056): a 60 dp face over its label, read by a screen reader
/// as a radio button in a group.
class _FeelOption extends StatelessWidget {
  const _FeelOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final theme = Theme.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      selected: selected,
      button: true,
      label: label,
      // QA2-F01: excludeSemantics drops the InkWell's own tap action, so a
      // screen reader could not choose an answer without this.
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceXs),
          child: Column(
            children: <Widget>[
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  // d056: unselected faces sample `#F0F0F0` (the bubble
                  // grey), the chosen one the rating yellow.
                  color: selected
                      ? AzmTokens.rating
                      : (Theme.of(context).brightness == Brightness.dark
                            ? AzmTokens.inkControl
                            : AzmTokens.bubble),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 36,
                  color: selected ? AzmTokens.charcoal : surfaces.mutedText,
                ),
              ),
              const SizedBox(height: AzmTokens.spaceSm),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? null : surfaces.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
