import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/program_listing.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_choice_sheet.dart';
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../application/program_catalog.dart';
import 'program_screens.dart'
    show programDetailLocation, programScheduleLocation;

// ---------------------------------------------------------------------------
// CL1b (RFC-0009 §C.3.3, Q-9; PAR1-Q4 → absolute levels, D-056): the level
// under the plan's title (1.8.0 `p141`: «مبتدئ ✎», dump
// `ui/p141-ch-level-editor.xml`) is the programme's own level. A family with
// several levels opens "Choose the challenge level" on them; one level is a
// plain label. Before enrolment a choice opens the sibling's map; on the
// enrolled plan it switches the enrolment: at once with nothing done, after a
// "starts at day 1, history kept" sheet otherwise; offline nothing changes.
// The relative adjustment (RFC-0004, FB2b) moved to the plan's ⋮ menu.
// ---------------------------------------------------------------------------

/// The level under the plan's title, in white on the dark hero. With
/// [onSelected] null (a one-level family, or no family) it is a plain label
/// with no pencil.
class ProgramLevelEntry extends StatelessWidget {
  const ProgramLevelEntry({
    required this.level,
    super.key,
    this.onSelected,
    this.busy = false,
  });

  final ExerciseDifficulty level;
  final VoidCallback? onSelected;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final name = difficultyLabel(l10n, level);
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: AzmTokens.surface);
    if (onSelected == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AzmTokens.minTapTarget),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          child: Text(
            name,
            key: const Key('program-level-label'),
            style: style,
          ),
        ),
      );
    }
    final onTap = busy ? null : onSelected;
    return Semantics(
      container: true,
      button: true,
      label: l10n.rp2bLevelPickerEdit(name),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: const Key('program-level-entry'),
        borderRadius: BorderRadius.circular(AzmTokens.radiusControl),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AzmTokens.minTapTarget),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  name,
                  key: const Key('program-level-current'),
                  style: style,
                ),
              ),
              const SizedBox(width: AzmTokens.spaceSm),
              const Icon(Icons.edit, size: 18, color: AzmTokens.surface),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Choose the challenge level" over [family]'s levels, easiest first, with
/// [current] selected. Returns the chosen member, or null on dismiss or on
/// the same level.
Future<ProgramListing?> showProgramLevelSheet(
  BuildContext context, {
  required ProgramFamily family,
  required ExerciseDifficulty current,
}) async {
  final l10n = AppL10n.of(context);
  final level = await showAzmWheelChoiceSheet<ExerciseDifficulty>(
    context: context,
    title: l10n.rp2bLevelPickerTitle,
    sheetKey: const Key('program-level-sheet'),
    confirmKey: const Key('program-level-done'),
    confirmLabel: l10n.rp2AdjustDone,
    initial: current,
    choices: <AzmWheelChoice<ExerciseDifficulty>>[
      for (final level in family.levels)
        AzmWheelChoice<ExerciseDifficulty>(
          key: Key('program-level-option-${level.name}'),
          value: level,
          label: difficultyLabel(l10n, level),
        ),
    ],
  );
  if (level == null || level == current) return null;
  return family.atLevel(level);
}

/// Switches the active enrolment [enrollment] to [target], a sibling level
/// (RFC-0009 §C.3.3). With [completedCount] > 0 the user first confirms that
/// the new level starts at day 1 and the history is kept. On success the new
/// plan opens; a failure before anything changed (offline included) says
/// so; a failure after the old enrolment was left offers Retry.
///
/// The plan page that started the switch is rebuilt (and may be replaced)
/// once the old enrolment is left, so everything after the first await goes
/// through the root navigator, the messenger, the router and the provider
/// container captured here, never through [context].
Future<void> runLevelSwitch(
  BuildContext context, {
  required ProgramEnrollmentView enrollment,
  required int completedCount,
  required ProgramListing target,
}) async {
  final l10n = AppL10n.of(context);
  final levelName = difficultyLabel(l10n, target.level);
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  if (completedCount > 0) {
    final confirmed = await showModalBottomSheet<bool>(
      context: navigator.context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => _SwitchConfirmSheet(levelName: levelName),
    );
    if (confirmed != true || !navigator.mounted) return;
  }
  final controller = container.read(levelSwitchControllerProvider.notifier);
  while (true) {
    final switched = await controller.switchTo(
      enrollmentId: enrollment.id,
      targetReleaseId: target.release.id,
    );
    if (!navigator.mounted) return;
    if (switched) {
      messenger.showSnackBar(
        SnackBar(
          key: const Key('level-switch-done'),
          content: Text(l10n.cl1bLevelSwitchDone(levelName)),
        ),
      );
      router.go(programScheduleLocation(target.release.id));
      return;
    }
    final state = container.read(levelSwitchControllerProvider);
    final failure =
        state.failure ?? const AzmFailure(kind: AzmErrorKind.unknown);
    if (!state.leftPrevious) {
      controller.clearFailure();
      messenger.showSnackBar(
        SnackBar(
          key: const Key('level-switch-error'),
          content: Text(
            failure.kind == AzmErrorKind.network
                ? l10n.cl1bLevelSwitchOffline
                : failure.localizedMessage(l10n),
          ),
        ),
      );
      return;
    }
    final retry = await showDialog<bool>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        key: const Key('level-switch-failed'),
        title: Text(l10n.cl1bLevelSwitchFailedTitle),
        content: Text(
          '${l10n.cl1bLevelSwitchFailedBody(levelName)}\n\n'
          '${failure.localizedMessage(l10n)}',
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('level-switch-close'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cl1bClose),
          ),
          FilledButton(
            key: const Key('level-switch-retry'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.actionRetry),
          ),
        ],
      ),
    );
    if (!navigator.mounted) return;
    if (retry != true) {
      // No active programme now: the new level's map, where "Go" enrols.
      router.go(programDetailLocation(target.release.id));
      return;
    }
  }
}

/// "Start the new level?" (Q-9): the new level starts at day 1 and the
/// history is kept.
class _SwitchConfirmSheet extends StatelessWidget {
  const _SwitchConfirmSheet({required this.levelName});

  final String levelName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('level-switch-sheet'),
        padding: const EdgeInsets.fromLTRB(
          AzmTokens.spaceLg,
          0,
          AzmTokens.spaceLg,
          AzmTokens.spaceLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                l10n.cl1bLevelSwitchTitle(levelName),
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(l10n.cl1bLevelSwitchBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: AzmTokens.spaceLg),
            AzmPrimaryButton(
              key: const Key('level-switch-confirm'),
              label: l10n.cl1bLevelSwitchAction,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            TextButton(
              key: const Key('level-switch-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.actionCancel),
            ),
          ],
        ),
      ),
    );
  }
}
