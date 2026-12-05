import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../health_connect/presentation/health_connect_widgets.dart';
import '../../workout/application/active_workout_controller.dart';
import '../application/progress_reset.dart';

/// Opens "Restart progress" (RFC-0010 §F.4, the reference's p118/p135 row
/// and its confirmation). The one entry point: the programme's ⋮ menu and
/// PF3's Workout settings row call it.
Future<void> showRestartProgressSheet(BuildContext context) =>
    showAzmBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const RestartProgressSheet(),
    );

/// The confirmation sheet: what is deleted and what stays (§F.1), the
/// RFC-0006 §F.3 unticked Health Connect checkbox, the destructive action,
/// and the offline, error and done states. A reset is never queued.
class RestartProgressSheet extends ConsumerStatefulWidget {
  const RestartProgressSheet({super.key});

  @override
  ConsumerState<RestartProgressSheet> createState() =>
      _RestartProgressSheetState();
}

class _RestartProgressSheetState extends ConsumerState<RestartProgressSheet> {
  bool _removeFromHealthConnect = false;
  bool _offline = false;
  String? _error;
  ProgressResetDone? _done;

  Future<void> _submit() async {
    final l10n = AppL10n.of(context);
    setState(() {
      _offline = false;
      _error = null;
    });
    final outcome = await ref
        .read(progressResetControllerProvider.notifier)
        .reset(removeFromHealthConnect: _removeFromHealthConnect);
    if (!mounted) return;
    setState(() {
      switch (outcome) {
        case ProgressResetDone():
          _done = outcome;
        case ProgressResetOffline():
          _offline = true;
        case ProgressResetFailed(:final failure):
          _error = l10n.prg2RestartFailed(failure.localizedMessage(l10n));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    // Watched so the request id lives as long as the sheet.
    final working = ref.watch(progressResetControllerProvider);
    final done = _done;
    if (done != null) {
      final healthConnectLine = healthConnectRemovalMessage(
        l10n,
        done.healthConnect,
      );
      return AzmBottomSheetScaffold(
        title: l10n.prg2RestartDoneTitle,
        bodyKey: const Key('restart-progress-done'),
        children: <Widget>[
          Semantics(liveRegion: true, child: Text(l10n.prg2RestartDoneBody)),
          if (healthConnectLine != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              healthConnectLine,
              key: const Key('restart-progress-health-connect'),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceMd),
          FilledButton(
            key: const Key('restart-progress-close'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: () {
              final router = GoRouter.maybeOf(context);
              Navigator.of(context).pop();
              // The reference restarts Home after the reset (B.12).
              router?.go(AzmRoutes.homePath);
            },
            child: Text(l10n.actionDone),
          ),
        ],
      );
    }
    final hasWorkout = ref.watch(activeWorkoutControllerProvider) != null;
    final error = _error;
    return PopScope(
      canPop: !working,
      child: AzmBottomSheetScaffold(
        title: l10n.prg2RestartTitle,
        bodyKey: const Key('restart-progress-sheet'),
        children: <Widget>[
          Text(l10n.prg2RestartClears),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(l10n.prg2RestartKeeps),
          if (hasWorkout) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              l10n.prg2RestartActiveWorkout,
              key: const Key('restart-progress-active-workout'),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceSm),
          HealthConnectRemovalCheckbox(
            value: _removeFromHealthConnect,
            onChanged: (value) =>
                setState(() => _removeFromHealthConnect = value),
            enabled: !working,
          ),
          if (_offline)
            _Line(
              key: const Key('restart-progress-offline'),
              icon: Icons.wifi_off,
              text: l10n.prg2RestartOffline,
              color: context.azmSurfaces.mutedText,
            )
          else if (error != null)
            _Line(
              key: const Key('restart-progress-error'),
              icon: Icons.error_outline,
              text: error,
              color: theme.colorScheme.error,
            ),
          const SizedBox(height: AzmTokens.spaceSm),
          FilledButton(
            key: const Key('restart-progress-submit'),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: working ? null : _submit,
            child: working
                ? Semantics(
                    label: l10n.stateLoading,
                    child: const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Text(
                    _offline || error != null
                        ? l10n.actionRetry
                        : l10n.prg2RestartAction,
                  ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          OutlinedButton(
            key: const Key('restart-progress-cancel'),
            style: OutlinedButton.styleFrom(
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

/// The offline or error line, announced when it appears.
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    required this.color,
    super.key,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AzmTokens.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: color),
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
