import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/workout.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_choice_sheet.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/domain/prescription_adjustment.dart';
import '../../workout/presentation/adjusted_plan_label.dart';
import '../../workout/presentation/workout_labels.dart';
import '../application/plan_adjustment.dart';
import '../application/program_controller.dart';
import 'plan_widgets.dart';

// ---------------------------------------------------------------------------
// RFC-0004 §D.3 "Adjust plan" — RP2b (D-048, REA2-Q3): 1.8.0 has no
// easier/harder flow; its level picker (`p141`) took its place until CL1b
// gave the title the programme's absolute level (PAR1-Q4); the ⋮ menu's
// "Adjust difficulty" entry now opens the picker on the five levels of
// `adjust_program_difficulty`; the preview read is the "coach is working"
// screen (d104: ring, "Wait a sec…"); the result is the before/after table
// (d107) with Apply and "No, I prefer my previous plan". AZM applies only on
// Apply, so FB2b's server path, idempotency and undo are unchanged.
// ---------------------------------------------------------------------------

/// The plan menu's adjust entries. CL1b (PAR1-Q4, D-056): the level under
/// the plan's title is the programme's absolute level now, so the RFC-0004
/// relative adjustment (−2…+2, FB2b) is the ⋮ menu's "Adjust difficulty
/// (current)" entry, which opens the same five-level picker; then "Undo last
/// change" (d102) while the newest row is a change (not an undo). None for
/// an enrolment that is not active, when the build flag is off and once the
/// server answered `ADJUSTMENT_UNAVAILABLE`.
List<PopupMenuEntry<VoidCallback>> adjustPlanMenuEntries(
  BuildContext context,
  WidgetRef ref,
  ProgramSchedule schedule,
) {
  final enrollmentId = schedule.enrollment.id;
  if (!_adjustable(ref, schedule)) {
    return const <PopupMenuEntry<VoidCallback>>[];
  }
  final l10n = AppL10n.of(context);
  final action = ref.watch(planAdjustmentControllerProvider);
  final current = ref.watch(currentAdjustmentProvider(enrollmentId));
  final latest = current.valueOrNull;
  final level = latest?.level ?? 0;
  final name = current.isLoading && !current.hasValue
      ? l10n.stateLoading
      : adjustLevelName(l10n, level);
  return <PopupMenuEntry<VoidCallback>>[
    PopupMenuItem<VoidCallback>(
      key: const Key('adjust-plan-entry'),
      enabled: !action.busy,
      value: () => showAdjustPlanSheet(
        context,
        enrollmentId: enrollmentId,
        currentLevel: level,
      ),
      child: Row(
        children: <Widget>[
          // DR7c: the plan menu's white on its dark popup.
          const Icon(Icons.tune),
          const SizedBox(width: AzmTokens.spaceSmMd),
          Flexible(
            child: Text(
              l10n.cl1bAdjustDifficulty(name),
              key: const Key('adjust-plan-current'),
            ),
          ),
        ],
      ),
    ),
    if (latest != null && latest.source != AdjustmentSource.undo)
      PopupMenuItem<VoidCallback>(
        key: const Key('adjust-plan-undo-last'),
        enabled: !action.busy,
        value: () => undoLastAdjustment(
          context,
          enrollmentId: enrollmentId,
          last: latest,
        ),
        child: Row(
          children: <Widget>[
            // DR7c: the plan menu's white on its dark popup.
            const Icon(Icons.undo),
            const SizedBox(width: AzmTokens.spaceSmMd),
            Flexible(child: Text(l10n.adjustUndoLast)),
          ],
        ),
      ),
  ];
}

bool _adjustable(WidgetRef ref, ProgramSchedule schedule) =>
    adjustPlanEnabled &&
    !ref.watch(adjustmentUnavailableProvider) &&
    !schedule.allCompleted;

/// Opens the level picker (1.8.0 `p141`, dump `ui/p141-ch-level-editor
/// .xml`: "Choose the challenge level", the wheel, Done) on the five levels
/// of `adjust_program_difficulty`, easiest first, the current one
/// selected; after Done on another level, the before/after preview, which
/// applies only on Apply. The name is kept from the FB2b sheet.
Future<void> showAdjustPlanSheet(
  BuildContext context, {
  required String enrollmentId,
  required int currentLevel,
}) async {
  final l10n = AppL10n.of(context);
  final level = await showAzmWheelChoiceSheet<int>(
    context: context,
    title: l10n.rp2bLevelPickerTitle,
    sheetKey: const Key('adjust-plan-sheet'),
    confirmKey: const Key('adjust-done'),
    confirmLabel: l10n.rp2AdjustDone,
    initial: currentLevel,
    choices: <AzmWheelChoice<int>>[
      for (var level = -2; level <= 2; level++)
        AzmWheelChoice<int>(
          // The FB2b/RP2 keys: the step from the current level, and
          // "original" for level 0 away from it.
          key: Key(
            level == 0 && currentLevel != 0
                ? 'adjust-option-original'
                : 'adjust-option-${level - currentLevel}',
          ),
          value: level,
          label: adjustLevelName(l10n, level),
        ),
    ],
  );
  if (level == null || level == currentLevel || !context.mounted) return;
  await openAdjustPlanPreview(
    context,
    query: AdjustmentPreviewQuery(enrollmentId: enrollmentId, level: level),
    source: AdjustmentSource.userChoice,
  );
}

/// Opens the before/after preview; after Apply, the snackbar "Your plan was
/// updated" with Undo. Used by the choice screen and by the §D.4 suggestion
/// card (`delta` ±1, [AdjustmentSource.suggestion]).
Future<void> openAdjustPlanPreview(
  BuildContext context, {
  required AdjustmentPreviewQuery query,
  required AdjustmentSource source,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final l10n = AppL10n.of(context);
  // QA2-F06: the controller outlives the screen, so a failed Apply (offline
  // or server) of an earlier, cancelled preview must not greet this one.
  final controller = container.read(planAdjustmentControllerProvider.notifier);
  if (!container.read(planAdjustmentControllerProvider).busy) {
    controller.clearFailure();
  }
  // QA2-F10: a full-screen page above the tab shell, so the bottom tab bar
  // is not drawn under Apply/Cancel.
  final result = await Navigator.of(context, rootNavigator: true)
      .push<_PreviewOutcome>(
        MaterialPageRoute<_PreviewOutcome>(
          builder: (_) => AdjustPlanPreviewScreen(query: query, source: source),
        ),
      );
  if (result == null || messenger == null) return;
  messenger.hideCurrentSnackBar();
  final applied = result.applied;
  if (applied == null) {
    // ENROLLMENT_NOT_ACTIVE or ADJUSTMENT_UNAVAILABLE closed the preview.
    messenger.showSnackBar(
      SnackBar(content: Text(result.failure!.localizedMessage(l10n))),
    );
    return;
  }
  messenger.showSnackBar(
    SnackBar(
      key: const Key('adjust-plan-updated'),
      content: Text(l10n.adjustUpdated),
      action: SnackBarAction(
        key: const Key('adjust-plan-snackbar-undo'),
        label: l10n.adjustUndo,
        // QA2-F11: the undo's own outcome is reported, as "Undo last
        // change" does.
        onPressed: () => _undoAndReport(
          container,
          messenger,
          l10n,
          enrollmentId: query.enrollmentId,
          last: applied,
        ),
      ),
    ),
  );
}

/// "Undo last change": sends the row's `previous_level` with `undo`.
Future<void> undoLastAdjustment(
  BuildContext context, {
  required String enrollmentId,
  required EnrollmentAdjustment last,
}) async {
  await _undoAndReport(
    ProviderScope.containerOf(context, listen: false),
    ScaffoldMessenger.maybeOf(context),
    AppL10n.of(context),
    enrollmentId: enrollmentId,
    last: last,
  );
}

/// Sends the undo and shows its result: "Your plan was updated", offline, or
/// the server's message. A failure is cleared so it does not greet the next
/// preview.
Future<void> _undoAndReport(
  ProviderContainer container,
  ScaffoldMessengerState? messenger,
  AppL10n l10n, {
  required String enrollmentId,
  required EnrollmentAdjustment last,
}) async {
  final controller = container.read(planAdjustmentControllerProvider.notifier);
  final row = await controller.undo(enrollmentId: enrollmentId, last: last);
  final failure = container.read(planAdjustmentControllerProvider).failure;
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        row != null
            ? l10n.adjustUpdated
            : failure?.kind == AzmErrorKind.network
            ? l10n.adjustOffline
            : (failure ?? const AzmFailure(kind: AzmErrorKind.unknown))
                  .localizedMessage(l10n),
      ),
    ),
  );
  if (row == null) controller.clearFailure();
}

class _PreviewOutcome {
  const _PreviewOutcome({this.applied, this.failure});

  final EnrollmentAdjustment? applied;
  final AzmFailure? failure;
}

/// The before/after screen (d107) on white: the coach, the headline, the
/// count of remaining training days and the fixed notes, then one
/// "Preview · workout" table per remaining workout, Apply and "No, I prefer
/// my previous plan". While the preview is read it is the "coach is
/// working" screen (d104). The states of §D.3 stay: loading, offline,
/// workout in progress, error with retry, `ENROLLMENT_NOT_ACTIVE`, success.
class AdjustPlanPreviewScreen extends ConsumerWidget {
  const AdjustPlanPreviewScreen({
    required this.query,
    required this.source,
    super.key,
  });

  final AdjustmentPreviewQuery query;
  final AdjustmentSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final preview = ref.watch(adjustmentPreviewProvider(query));
    final action = ref.watch(planAdjustmentControllerProvider);
    final value = preview.valueOrNull;
    final loading = preview.isLoading && value == null;

    Future<void> retry() async {
      ref.read(planAdjustmentControllerProvider.notifier).clearFailure();
      ref.invalidate(adjustmentPreviewProvider(query));
    }

    Widget body;
    if (loading) {
      body = const _CoachWorking();
    } else if (preview.hasError && value == null) {
      final failure = preview.error is AzmFailure
          ? preview.error! as AzmFailure
          : const AzmFailure(kind: AzmErrorKind.unknown);
      final offline = failure.kind == AzmErrorKind.network;
      // Scrollable: the footer stays pinned and 200 % text must not overflow.
      body = ListView(
        children: <Widget>[
          AzmStateView(
            key: Key(
              offline ? 'adjust-preview-offline' : 'adjust-preview-error',
            ),
            icon: offline ? Icons.cloud_off_outlined : Icons.error_outline,
            tone: AzmStateTone.danger,
            // QA2-F09: nothing saved is shown here, so not `stateOffline`.
            title: offline ? l10n.ux2OfflineTitle : l10n.error_kind_unknown,
            message: offline
                ? l10n.adjustOffline
                : failure.localizedMessage(l10n),
            primaryActionLabel: l10n.actionRetry,
            onPrimaryAction: retry,
          ),
        ],
      );
    } else {
      body = _PreviewBody(preview: value!);
    }

    final canApply =
        value != null &&
        value.isWithinRange &&
        !action.busy &&
        !action.isOffline;
    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      appBar: AppBar(
        backgroundColor: context.azmSurfaces.card,
        title: const SizedBox.shrink(),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: body),
            _PreviewFooter(
              action: action,
              loading: loading,
              // QA2-F04: only a network failure of the read is "offline"; a
              // server error is already explained by the body's error view.
              offline:
                  action.isOffline ||
                  (preview.hasError &&
                      value == null &&
                      preview.error is AzmFailure &&
                      (preview.error! as AzmFailure).kind ==
                          AzmErrorKind.network),
              onRetry: retry,
              onCancel: () => Navigator.of(context).pop(),
              onApply: canApply
                  ? () => _apply(context, ref, value.targetLevel)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _apply(BuildContext context, WidgetRef ref, int level) async {
    final controller = ref.read(planAdjustmentControllerProvider.notifier);
    final row = await controller.apply(
      enrollmentId: query.enrollmentId,
      level: level,
      source: source,
    );
    if (!context.mounted) return;
    if (row != null) {
      Navigator.of(context).pop(_PreviewOutcome(applied: row));
      return;
    }
    final failure = ref.read(planAdjustmentControllerProvider).failure;
    final code = failure?.code;
    if (code == AzmErrorCode.enrollmentNotActive ||
        code == AzmErrorCode.enrollmentNotFound ||
        code == AzmErrorCode.adjustmentUnavailable) {
      controller.clearFailure();
      Navigator.of(context).pop(_PreviewOutcome(failure: failure));
    } else if (code == AzmErrorCode.adjustmentInvalid) {
      ref.invalidate(adjustmentPreviewProvider(query));
    }
  }
}

/// d104 (`ui/d104-ar-adjust-gen.xml`): the 75 dp coach, "Your coach is
/// working for you…", the ring in the middle and the line under it. The
/// reference counts a percentage; AZM's read has no progress to report, so
/// the ring shows no number.
class _CoachWorking extends StatelessWidget {
  const _CoachWorking();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return ListView(
      key: const Key('adjust-preview-loading'),
      padding: const EdgeInsets.symmetric(horizontal: 27),
      children: <Widget>[
        const SizedBox(height: 37),
        const Center(child: AzmCoachAvatar(size: 75)),
        const SizedBox(height: 21),
        Text(
          l10n.rp2AdjustWorkingTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 56),
        Center(
          child: SizedBox.square(
            dimension: 200,
            // The ring fills toward 90 % once while the read runs (the
            // reference counts up); it never claims the read is done.
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 0.9),
              duration: const Duration(seconds: 2),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: 22,
                strokeCap: StrokeCap.round,
                backgroundColor: context.azmSurfaces.track,
                semanticsLabel: l10n.stateLoading,
              ),
            ),
          ),
        ),
        const SizedBox(height: 40),
        Text(
          l10n.rp2AdjustWorkingBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _PreviewBody extends ConsumerWidget {
  const _PreviewBody({required this.preview});

  final AdjustmentPreview preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.azmSurfaces.mutedText,
    );
    final running = ref.watch(activeWorkoutControllerProvider)?.isRunning;
    final schedule = ref.watch(programScheduleProvider).valueOrNull;
    final inProgress =
        (running ?? false) ||
        (schedule?.days.any((day) => day.hasActiveSession) ?? false);

    return ListView(
      key: const Key('adjust-preview'),
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
        AzmTokens.spaceMd,
        AzmTokens.spaceMd,
      ),
      children: <Widget>[
        const Center(child: AzmCoachAvatar(size: 75)),
        const SizedBox(height: 17),
        Text(
          l10n.adjustPreviewTitle(adjustLevelName(l10n, preview.targetLevel)),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.adjustAppliesToDays(preview.remainingDays),
          key: const Key('adjust-preview-count'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: AzmTokens.spaceXs),
        Text(l10n.adjustNoteWarmup, textAlign: TextAlign.center, style: muted),
        Text(
          l10n.adjustNoteCompleted,
          textAlign: TextAlign.center,
          style: muted,
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        if (!PrescriptionAdjustmentRule.isValidLevel(preview.targetLevel))
          _Notice(icon: Icons.block, text: l10n.adjustLimitReached),
        if (inProgress)
          _Notice(
            key: const Key('adjust-preview-in-progress'),
            icon: Icons.schedule,
            text: l10n.feedbackLevelAppliesNext,
          ),
        if (preview.groups.isEmpty)
          AzmStateView(
            icon: Icons.event_available_outlined,
            title: l10n.stateEmpty,
            message: l10n.adjustNothingRemaining,
          ),
        for (final group in preview.groups) ...<Widget>[
          _GroupTable(group: group),
          const SizedBox(height: AzmTokens.spaceLg),
        ],
      ],
    );
  }
}

/// One remaining workout as d107's table: "Preview · workout" (the name
/// in blue), the number of days it covers, then the 38 dp header (black
/// "Before", blue "After", the arrow between) over the two shaded columns.
class _GroupTable extends StatelessWidget {
  const _GroupTable({required this.group});

  final AdjustmentPreviewGroup group;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final stacked = _Cells.stacked(context);
    final title = group.title ?? l10n.adjustPlanTitle;
    return Column(
      key: Key('adjust-group-${group.workoutReleaseId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          label: l10n.rp2AdjustPreviewOf(title),
          excludeSemantics: true,
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(text: l10n.rp2AdjustPreviewLabel),
                TextSpan(
                  text: title,
                  style: TextStyle(color: context.azmSurfaces.accent),
                ),
              ],
            ),
            style: theme.textTheme.titleMedium,
          ),
        ),
        Text(
          l10n.adjustWorkoutDays(group.dayCount),
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.azmSurfaces.mutedText,
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSmMd),
        ClipRRect(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!stacked) const _TableHeader(),
              Stack(
                children: <Widget>[
                  if (!stacked)
                    Positioned.fill(
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: ColoredBox(color: _beforeFill(context)),
                          ),
                          Expanded(
                            child: ColoredBox(color: _afterFill(context)),
                          ),
                        ],
                      ),
                    )
                  else
                    Positioned.fill(
                      child: ColoredBox(color: _afterFill(context)),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AzmTokens.spaceSmMd,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final row in group.rows) _PreviewRowView(row: row),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Color _beforeFill(BuildContext context) => context.azmSurfaces.divider;

Color _afterFill(BuildContext context) => context.azmSurfaces.surfaceMuted;

/// d107's header: "Before" white on black at the start, "After" white on
/// the solid blue at the end, an arrow from one to the other.
class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final style = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: AzmTokens.surface);
    return ExcludeSemantics(
      child: SizedBox(
        height: 38,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: ColoredBox(
                    color: AzmTokens.charcoal,
                    child: Center(
                      child: Text(l10n.rp2AdjustBefore, style: style),
                    ),
                  ),
                ),
                Expanded(
                  child: ColoredBox(
                    color: AzmTokens.action,
                    child: Center(
                      child: Text(l10n.rp2AdjustAfter, style: style),
                    ),
                  ),
                ),
              ],
            ),
            const Icon(Icons.arrow_forward, size: 14, color: AzmTokens.surface),
          ],
        ),
      ),
    );
  }
}

class _PreviewRowView extends StatelessWidget {
  const _PreviewRowView({required this.row});

  final AdjustmentPreviewRow row;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final name = row.exerciseName ?? l10n.workoutExerciseFallback;
    String cell(ItemSnapshot item) =>
        l10n.adjustTargetSets(targetLabel(l10n, item), formatNumber(item.sets));
    final now = cell(row.now);
    final after = cell(row.after);
    final changed = now != after;
    final nameStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w500,
      color: theme.colorScheme.onSurface,
    );
    final countStyle = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurface,
    );
    return Semantics(
      key: Key('adjust-row-${row.workoutItemId}'),
      container: true,
      label: l10n.adjustRowSemantics(name, now, after),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        child: _Cells(
          exercise: name,
          now: now,
          after: after,
          style: nameStyle,
          countStyle: countStyle,
          afterStyle: changed
              ? countStyle?.copyWith(color: context.azmSurfaces.accent)
              : null,
        ),
      ),
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells({
    required this.exercise,
    required this.now,
    required this.after,
    this.style,
    this.countStyle,
    this.afterStyle,
  });

  final String exercise;
  final String now;
  final String after;
  final TextStyle? style;
  final TextStyle? countStyle;
  final TextStyle? afterStyle;

  /// Large text (the 200 % check) has no room for two columns: each row
  /// then stacks the exercise over "Now: …" and "After: …".
  static bool stacked(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;

  @override
  Widget build(BuildContext context) {
    if (stacked(context)) {
      final l10n = AppL10n.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(exercise, style: style?.copyWith(fontWeight: FontWeight.w600)),
          Text(l10n.ux2AdjustStackedNow(now), style: countStyle),
          Text(
            l10n.ux2AdjustStackedAfter(after),
            style: afterStyle ?? countStyle,
          ),
        ],
      );
    }
    Widget half(String count, TextStyle? countTextStyle) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 5, child: Text(exercise, style: style)),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(
            flex: 4,
            child: Text(count, textAlign: TextAlign.end, style: countTextStyle),
          ),
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        half(now, countStyle),
        const SizedBox(width: 22),
        half(after, afterStyle ?? countStyle),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, super.key});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: context.azmSurfaces.accent),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

/// d107's bottom: the 60 dp Apply pill 16 dp from the edges, "No, I prefer
/// my previous plan" under it in the secondary grey. While the preview is
/// read the pill is the disabled "Wait a sec…" of d104.
class _PreviewFooter extends StatelessWidget {
  const _PreviewFooter({
    required this.action,
    required this.loading,
    required this.offline,
    required this.onRetry,
    required this.onCancel,
    required this.onApply,
  });

  final PlanAdjustmentState action;
  final bool loading;
  final bool offline;
  final Future<void> Function() onRetry;
  final VoidCallback onCancel;
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = action.failure;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (offline) ...<Widget>[
            Row(
              key: const Key('adjust-apply-offline'),
              children: <Widget>[
                const Icon(Icons.cloud_off_outlined),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(child: Text(l10n.adjustOffline)),
                if (action.isOffline)
                  TextButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
              ],
            ),
            const SizedBox(height: AzmTokens.spaceSm),
          ] else if (failure != null) ...<Widget>[
            Row(
              key: const Key('adjust-apply-error'),
              children: <Widget>[
                Icon(
                  Icons.error_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(child: Text(failure.localizedMessage(l10n))),
              ],
            ),
            const SizedBox(height: AzmTokens.spaceSm),
          ],
          if (action.busy)
            const SizedBox(
              height: azmProminentButtonHeight,
              child: Center(child: _BusySpinner()),
            )
          else
            AzmPrimaryButton(
              key: const Key('adjust-apply'),
              minHeight: azmProminentButtonHeight,
              label: loading
                  ? l10n.rp2AdjustWait
                  : failure != null && !offline
                  ? l10n.actionRetry
                  : l10n.adjustApply,
              onPressed: onApply,
            ),
          TextButton(
            key: const Key('adjust-cancel'),
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: context.azmSurfaces.mutedText,
              textStyle: Theme.of(context).textTheme.bodySmall,
            ),
            child: Text(l10n.rp2AdjustKeepPrevious),
          ),
        ],
      ),
    );
  }
}

/// QA2-F17: a spinner that replaces a button keeps a spoken name.
class _BusySpinner extends StatelessWidget {
  const _BusySpinner();

  @override
  Widget build(BuildContext context) =>
      CircularProgressIndicator(semanticsLabel: AppL10n.of(context).ux2Busy);
}
