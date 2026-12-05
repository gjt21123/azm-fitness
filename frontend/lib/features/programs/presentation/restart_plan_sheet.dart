import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../workout/presentation/workout_screens.dart';
import '../application/plan_restart.dart';

/// Opens "Restart plan" (RFC-0011 §F, DR7c) for [target]. On success the
/// sheet closes, the new enrolment's map opens (a re-release may change the
/// release) and a short toast says the plan starts again at day 1.
/// [scheduleLocation] builds the map's location for a release id.
Future<void> showRestartPlanSheet(
  BuildContext context, {
  required PlanRestartTarget target,
  required String Function(String programReleaseId) scheduleLocation,
}) => showAzmBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  builder: (_) =>
      RestartPlanSheet(target: target, scheduleLocation: scheduleLocation),
);

/// The confirmation (§F.6 copy), the newer-release line (Q-10), the
/// open-workout step (`SESSION_ACTIVE_EXISTS`) and the offline and error
/// states. A restart is never queued; its client id survives a retry.
class RestartPlanSheet extends ConsumerStatefulWidget {
  const RestartPlanSheet({
    required this.target,
    required this.scheduleLocation,
    super.key,
  });

  final PlanRestartTarget target;
  final String Function(String programReleaseId) scheduleLocation;

  @override
  ConsumerState<RestartPlanSheet> createState() => _RestartPlanSheetState();
}

class _RestartPlanSheetState extends ConsumerState<RestartPlanSheet> {
  bool _offline = false;
  String? _error;
  PlanRestartBlocked? _blocked;

  @override
  void initState() {
    super.initState();
    // A workout of this plan running on this device: say so before any
    // call; the server would refuse the restart.
    final running = ref
        .read(planRestartControllerProvider.notifier)
        .runningWorkoutIn(widget.target.enrollmentId);
    if (running != null) {
      _blocked = PlanRestartBlocked(clientSessionId: running.clientSessionId);
    }
  }

  Future<void> _run(Future<PlanRestartOutcome> Function() call) async {
    final l10n = AppL10n.of(context);
    setState(() {
      _offline = false;
      _error = null;
    });
    final outcome = await call();
    if (!mounted) return;
    switch (outcome) {
      case PlanRestartDone(:final result):
        final messenger = ScaffoldMessenger.maybeOf(context);
        final router = GoRouter.maybeOf(context);
        Navigator.of(context).pop();
        router?.go(widget.scheduleLocation(result.programReleaseId));
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const Key('dr7c-restart-done'),
              content: Text(
                result.releaseChanged
                    ? l10n.dr7cRestartDoneNewRelease
                    : l10n.dr7cRestartDone,
              ),
            ),
          );
      case PlanRestartOffline():
        setState(() => _offline = true);
      case PlanRestartBlocked():
        setState(() => _blocked = outcome);
      case PlanRestartFailed(:final failure):
        setState(
          () => _error = l10n.dr7cRestartFailed(failure.localizedMessage(l10n)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final working = ref.watch(planRestartControllerProvider);
    final controller = ref.read(planRestartControllerProvider.notifier);
    final enrollmentId = widget.target.enrollmentId;
    final blocked = _blocked;
    final error = _error;
    final runningHere = controller.runningWorkoutIn(enrollmentId) != null;
    final retrying = _offline || error != null;

    Widget primary({
      required Key key,
      required String label,
      required VoidCallback onPressed,
    }) => FilledButton(
      key: key,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: working ? null : onPressed,
      child: working
          ? Semantics(
              label: l10n.stateLoading,
              child: const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Text(label, textAlign: TextAlign.center),
    );

    return PopScope(
      canPop: !working,
      child: AzmBottomSheetScaffold(
        title: l10n.dr7cRestartPlan,
        bodyKey: const Key('dr7c-restart-sheet'),
        children: <Widget>[
          Text(l10n.dr7cRestartBody, key: const Key('dr7c-restart-body')),
          if (widget.target.movesToNewRelease) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            _Line(
              key: const Key('dr7c-restart-new-release'),
              icon: Icons.new_releases_outlined,
              text: l10n.dr7cRestartNewRelease,
              color: theme.colorScheme.onSurface,
              live: false,
            ),
          ],
          if (blocked != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            _Line(
              key: const Key('dr7c-restart-blocked'),
              icon: Icons.timer_outlined,
              text: l10n.dr7cRestartBlocked,
              color: theme.colorScheme.onSurface,
            ),
          ],
          if (_offline)
            _Line(
              key: const Key('dr7c-restart-offline'),
              icon: Icons.wifi_off,
              text: l10n.dr7cRestartOffline,
              color: context.azmSurfaces.mutedText,
            )
          else if (error != null)
            _Line(
              key: const Key('dr7c-restart-error'),
              icon: Icons.error_outline,
              text: error,
              color: theme.colorScheme.error,
            ),
          const SizedBox(height: AzmTokens.spaceMd),
          if (blocked == null)
            primary(
              key: const Key('dr7c-restart-submit'),
              label: retrying ? l10n.actionRetry : l10n.dr7cRestartPlan,
              onPressed: () => _run(() => controller.restart(enrollmentId)),
            )
          else ...<Widget>[
            if (runningHere) ...<Widget>[
              primary(
                key: const Key('dr7c-restart-open-workout'),
                label: l10n.dr7cRestartOpenWorkout,
                onPressed: () {
                  final router = GoRouter.maybeOf(context);
                  Navigator.of(context).pop();
                  router?.go(workoutPlayerLocation);
                },
              ),
              const SizedBox(height: AzmTokens.spaceSm),
            ],
            OutlinedButton(
              key: const Key('dr7c-restart-discard'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: working
                  ? null
                  : () => _run(
                      () => controller.discardWorkoutAndRestart(
                        enrollmentId,
                        blocked,
                      ),
                    ),
              child: Text(
                retrying ? l10n.actionRetry : l10n.dr7cRestartDiscard,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            Text(
              l10n.dr7cRestartDiscardNote,
              key: const Key('dr7c-restart-discard-note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceSm),
          TextButton(
            key: const Key('dr7c-restart-cancel'),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: working ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.actionCancel),
          ),
        ],
      ),
    );
  }
}

/// A line with its icon; the offline, error and blocked lines are announced
/// when they appear.
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    required this.color,
    this.live = true,
    super.key,
  });

  final IconData icon;
  final String text;
  final Color color;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: live,
      child: Padding(
        padding: const EdgeInsets.only(top: AzmTokens.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(child: Icon(icon, color: color)),
            const SizedBox(width: AzmTokens.spaceSm),
            Expanded(
              child: Text(text, style: TextStyle(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
