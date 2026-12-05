import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/errors/azm_error.dart';
import '../../workout/presentation/adjusted_plan_label.dart';
import '../../workout/presentation/workout_settings_screen.dart';
import '../application/plan_adjustment.dart';
import '../application/program_controller.dart';
import 'adjust_plan.dart';
import '../application/program_catalog.dart';

/// The existing compile-time flag, scoped to this presentation for hermetic
/// flag-off route tests. Production always uses the existing build value.
final scheduleAdjustmentEnabledProvider = Provider<bool>(
  (ref) => adjustPlanEnabled,
);

/// D-063/FW-B61-1: an opt-in, schedule-owned entry. The modal returns an
/// operation before opening another route, so handlers retain the map context.
class ScheduleControlsEntry extends ConsumerStatefulWidget {
  const ScheduleControlsEntry({
    required this.schedule,
    required this.title,
    required this.busy,
    required this.onLeave,
    super.key,
  });

  final ProgramSchedule schedule;
  final String title;
  final bool busy;
  final Future<void> Function() onLeave;

  @override
  ConsumerState<ScheduleControlsEntry> createState() =>
      _ScheduleControlsEntryState();
}

class _ScheduleControlsEntryState extends ConsumerState<ScheduleControlsEntry> {
  final _focus = FocusNode(debugLabel: 'Plan controls');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final mapContext = context;
    final operation = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ScheduleControlsSheet(
        schedule: widget.schedule,
        title: widget.title,
        mapContext: mapContext,
        onLeave: widget.onLeave,
      ),
    );
    if (!mounted) return;
    if (operation != null) await operation();
    if (mounted) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final label = AppL10n.of(context).b62PlanControls;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: TextButton(
        key: const Key('schedule-plan-controls'),
        focusNode: _focus,
        style: TextButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        onPressed: widget.busy ? null : _open,
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label)),
            const SizedBox(width: 12),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    );
  }
}

class _ScheduleControlsSheet extends ConsumerWidget {
  const _ScheduleControlsSheet({
    required this.schedule,
    required this.title,
    required this.mapContext,
    required this.onLeave,
  });

  final ProgramSchedule schedule;
  final String title;
  final BuildContext mapContext;
  final Future<void> Function() onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final enrollmentId = schedule.enrollment.id;
    final busy =
        ref.watch(enrollmentActionControllerProvider).busy ||
        ref.watch(levelSwitchControllerProvider).busy ||
        ref.watch(planAdjustmentControllerProvider).busy;
    final adjustable =
        ref.watch(scheduleAdjustmentEnabledProvider) &&
        !schedule.allCompleted &&
        !ref.watch(adjustmentUnavailableProvider);
    final current = adjustable
        ? ref.watch(currentAdjustmentProvider(enrollmentId))
        : null;
    final readError = current?.error;
    final readUnavailable =
        readError is AzmFailure &&
        readError.code == AzmErrorCode.adjustmentUnavailable;
    final latest = current?.valueOrNull;
    // A failed/reloading read must never be represented as a verified zero.
    final verified = current != null && !current.isLoading && !current.hasError;
    void select(Future<void> Function() action) =>
        Navigator.of(context).pop(action);
    Widget row(Key key, String label, Future<void> Function()? action) =>
        TextButton(
          key: key,
          style: TextButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onPressed: action == null || busy ? null : () => select(action),
          child: Text(
            label,
            key: key == const Key('adjust-plan-entry')
                ? const Key('adjust-plan-current')
                : null,
          ),
        );
    return LayoutBuilder(
      builder: (context, constraints) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * .92),
          child: Padding(
            key: const Key('schedule-controls-sheet'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.b62PlanControls,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('schedule-controls-close'),
                      tooltip: l10n.pf6ActionClose,
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(title),
                        if (adjustable && !readUnavailable) ...<Widget>[
                          Semantics(
                            liveRegion: true,
                            child: row(
                              const Key('adjust-plan-entry'),
                              '${l10n.adjustPlanTitle}\n${current!.hasError
                                  ? (current.error is AzmFailure ? (current.error! as AzmFailure).localizedMessage(l10n) : l10n.error_kind_unknown)
                                  : current.isLoading
                                  ? l10n.stateLoading
                                  : l10n.adjustPlanCurrent(adjustLevelName(l10n, latest?.level ?? 0))}',
                              verified
                                  ? () => showAdjustPlanSheet(
                                      mapContext,
                                      enrollmentId: enrollmentId,
                                      currentLevel: latest?.level ?? 0,
                                    )
                                  : null,
                            ),
                          ),
                          if (current.hasError)
                            TextButton(
                              key: const Key('schedule-adjustment-retry'),
                              onPressed: busy
                                  ? null
                                  : () => ref.invalidate(
                                      currentAdjustmentProvider(enrollmentId),
                                    ),
                              child: Text(l10n.actionRetry),
                            ),
                          if (verified &&
                              latest != null &&
                              latest.source != AdjustmentSource.undo)
                            row(
                              const Key('adjust-plan-undo-last'),
                              l10n.adjustUndoLast,
                              () => undoLastAdjustment(
                                mapContext,
                                enrollmentId: enrollmentId,
                                last: latest,
                              ),
                            ),
                        ],
                        const Divider(),
                        row(
                          const Key('schedule-leave'),
                          l10n.actionLeaveProgram,
                          onLeave,
                        ),
                        const Divider(),
                        row(
                          const Key('schedule-workout-settings'),
                          l10n.rp3SettingsTitle,
                          () => openWorkoutSettings(mapContext),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
