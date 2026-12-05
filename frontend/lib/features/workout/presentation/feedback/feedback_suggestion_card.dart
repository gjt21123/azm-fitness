import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/l10n/app_localizations.dart';
import '../../../../app/theme/azm_surfaces.dart';
import '../../../../app/theme/azm_tokens.dart';
import '../../../../core/backend/azm_backend.dart';
import '../../../programs/application/plan_adjustment.dart';
import '../../../programs/application/program_controller.dart';
import '../../../programs/presentation/adjust_plan.dart';
import '../../application/active_workout_controller.dart';
import '../../application/feedback_suggestion.dart';

/// RFC-0004 §D.4: one card on the result screen after two completed
/// workouts of the same enrolment were rated the same non-neutral way.
///
/// Hidden while [enabled] is false ([feedbackSuggestionCardEnabled], on since
/// FB2b), while adjusting is unavailable (the build flag or
/// `ADJUSTMENT_UNAVAILABLE`), while loading, on a read failure, for a free
/// workout and when the rule says no.
class FeedbackSuggestionCard extends ConsumerStatefulWidget {
  const FeedbackSuggestionCard({
    required this.enrollmentId,
    super.key,
    this.currentClientSessionId,
    this.enabled = feedbackSuggestionCardEnabled,
    this.onPreview,
  });

  final String? enrollmentId;

  /// The summary's own session, left out of the rule (RV1-F03).
  final String? currentClientSessionId;
  final bool enabled;

  /// Overrides what "Preview change" does. By default it opens the
  /// adjust-plan preview at ±1 with `p_source = 'suggestion'` (§D.3).
  final ValueChanged<SuggestionDirection>? onPreview;

  @override
  ConsumerState<FeedbackSuggestionCard> createState() =>
      _FeedbackSuggestionCardState();
}

class _FeedbackSuggestionCardState
    extends ConsumerState<FeedbackSuggestionCard> {
  bool _dismissed = false;
  bool _marked = false;

  @override
  Widget build(BuildContext context) {
    final enrollmentId = widget.enrollmentId;
    if (!widget.enabled ||
        !adjustPlanEnabled ||
        enrollmentId == null ||
        _dismissed ||
        ref.watch(adjustmentUnavailableProvider)) {
      return const SizedBox.shrink();
    }
    final enrollment = ref
        .watch(activeEnrollmentProvider)
        .maybeWhen(data: (value) => value, orElse: () => null);
    final startedOn = DateTime.tryParse(enrollment?.startedOn ?? '');
    if (enrollment == null ||
        enrollment.id != enrollmentId ||
        startedOn == null) {
      return const SizedBox.shrink();
    }
    final direction = ref
        .watch(
          feedbackSuggestionProvider(
            FeedbackSuggestionQuery(
              enrollmentId: enrollmentId,
              enrolledOn: startedOn,
              currentClientSessionId: widget.currentClientSessionId,
            ),
          ),
        )
        .maybeWhen(data: (value) => value, orElse: () => null);
    if (direction == null) return const SizedBox.shrink();
    if (!_marked) {
      _marked = true;
      final now = ref.read(workoutClockProvider).now();
      ref.read(feedbackSuggestionStoreProvider).markShown(enrollmentId, now);
    }

    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final ValueChanged<SuggestionDirection> onPreview =
        widget.onPreview ??
        (direction) => openAdjustPlanPreview(
          context,
          query: AdjustmentPreviewQuery(
            enrollmentId: enrollmentId,
            delta: direction == SuggestionDirection.harder ? 1 : -1,
          ),
          source: AdjustmentSource.suggestion,
        );
    return Container(
      key: const Key('feedback-suggestion'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AzmTokens.spaceMd),
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      decoration: BoxDecoration(
        color: context.azmSurfaces.card,
        border: Border.all(color: context.azmSurfaces.cardBorder),
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            direction == SuggestionDirection.harder
                ? l10n.feedbackSuggestHarder
                : l10n.feedbackSuggestEasier,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            l10n.feedbackLevelAppliesNext,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSmMd),
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceSm,
            children: <Widget>[
              FilledButton(
                key: const Key('feedback-suggestion-preview'),
                onPressed: () => onPreview(direction),
                child: Text(l10n.feedbackSuggestPreview),
              ),
              TextButton(
                key: const Key('feedback-suggestion-not-now'),
                onPressed: () => setState(() => _dismissed = true),
                child: Text(l10n.feedbackSuggestNotNow),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
