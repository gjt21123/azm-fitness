import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart' show WorkoutSessionSummary;
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_dialog.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../home/presentation/home_week.dart';
import '../../progress/application/progress_controller.dart';
import '../application/custom_workouts_controller.dart';

// ---------------------------------------------------------------------------
// CW1b (RFC-0008 §D.2): the custom workouts list. Empty: 1.8.0 `p080`,
// measured from `ui/p080-custom-list-empty.xml` (dp = px × 160 / 476);
// with workouts: the [WIREFRAME] of §D.2 on `core/ui` cards.
// ---------------------------------------------------------------------------

/// The summary line "N exercises · ~M min" of a card and of the builder.
String customWorkoutSummary(AppL10n l10n, int count, int seconds) =>
    l10n.cw1bSummary(
      l10n.cw1bExerciseCount(count),
      seconds <= 0 ? 0 : (seconds / 60).ceil(),
    );

/// `p080`: a 36 dp title row with the back arrow, then the list or the
/// empty state (the illustration slot, the 17 dp muted line and the 55 dp
/// gradient «إنشاء +» pill, 32 dp from the sides). The list is newest
/// first, one card per definition with an overflow menu (Edit, Delete) and
/// the create pill under it, disabled at 50. Offline shows the device copy
/// under a banner with creation, edit and delete disabled.
class CustomWorkoutsScreen extends ConsumerWidget {
  const CustomWorkoutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final list = ref.watch(customWorkoutsControllerProvider);

    final Widget body = switch (list) {
      AsyncData(:final value) => _Loaded(view: value),
      AsyncError(:final error) => _Failed(error: error),
      _ => const Center(
        child: CircularProgressIndicator(key: Key('custom-list-loading')),
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.cw1bListTitle)),
        centerTitle: false,
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}

class _Failed extends ConsumerWidget {
  const _Failed({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    final offline = failure.kind == AzmErrorKind.network;
    return Center(
      child: SingleChildScrollView(
        child: AzmStateView(
          key: Key(offline ? 'custom-list-offline' : 'custom-list-error'),
          icon: offline ? Icons.wifi_off : Icons.error_outline,
          tone: offline ? AzmStateTone.action : AzmStateTone.danger,
          title: offline ? l10n.stateOffline : l10n.cw1bLoadError,
          message: offline
              ? l10n.cw1bOfflineEmpty
              : failure.localizedMessage(l10n),
          primaryActionLabel: l10n.actionRetry,
          onPrimaryAction: () =>
              ref.read(customWorkoutsControllerProvider.notifier).refresh(),
        ),
      ),
    );
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded({required this.view});

  final CustomWorkoutsView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final offline = view.offline;
    final canCreate = !offline && !view.atLimit;
    // §B.3 "Last time", matched by `custom_workout_id`; nothing while the
    // history loads or failed (it is a decoration of its own read).
    final lastDone = lastCompletedByCustomWorkout(
      ref.watch(sessionHistoryProvider).valueOrNull ??
          const <WorkoutSessionSummary>[],
    );

    final create = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: AzmPrimaryButton(
        key: const Key('custom-create'),
        label: l10n.cw1bCreate,
        icon: Icons.add,
        onPressed: canCreate
            ? () => context.push(AzmRoutes.customWorkoutEditLocation())
            : null,
      ),
    );

    final banner = offline
        ? Container(
            key: const Key('custom-offline-banner'),
            width: double.infinity,
            color: surfaces.surfaceMuted,
            padding: const EdgeInsets.symmetric(
              horizontal: AzmTokens.spaceMd,
              vertical: AzmTokens.spaceSmMd,
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.wifi_off, color: surfaces.mutedText),
                const SizedBox(width: AzmTokens.spaceSmMd),
                Expanded(
                  child: Text(
                    l10n.cw1bOfflineBanner,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          )
        : null;

    if (view.workouts.isEmpty) {
      return Column(
        children: <Widget>[
          ?banner,
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(customWorkoutsControllerProvider.notifier).refresh(),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      key: const Key('custom-list-empty'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        // AZM's illustration slot (D-043: never the
                        // reference's coach photo).
                        ExcludeSemantics(
                          child: Container(
                            width: 118,
                            height: 118,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: surfaces.surfaceMuted,
                            ),
                            child: Icon(
                              Icons.fitness_center,
                              size: 52,
                              color: surfaces.accent,
                            ),
                          ),
                        ),
                        const SizedBox(height: AzmTokens.spaceLg),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 34),
                          child: Text(
                            l10n.cw1bEmptyBody,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                        ),
                        const SizedBox(height: AzmTokens.spaceXl),
                        create,
                        const SizedBox(height: AzmTokens.spaceXl),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: <Widget>[
        ?banner,
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(customWorkoutsControllerProvider.notifier).refresh(),
            child: ListView(
              key: const Key('custom-list'),
              padding: const EdgeInsets.fromLTRB(
                AzmTokens.spaceMd,
                AzmTokens.spaceSm,
                AzmTokens.spaceMd,
                AzmTokens.spaceLg,
              ),
              children: <Widget>[
                for (final workout in view.workouts)
                  _WorkoutCard(
                    workout: workout,
                    editable: !offline,
                    lastDone: lastDone[workout.id],
                  ),
                const SizedBox(height: AzmTokens.spaceMd),
                create,
                if (view.atLimit) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.cw1bLimitNote,
                    key: const Key('custom-limit-note'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _CardAction { edit, delete }

/// One definition: the name (plain text, user content), "N exercises · ~M
/// min", "Last time: date" once it was completed, and the overflow menu.
/// The card opens the custom preview (§D.10), offline too: a run starts
/// from the device copy.
class _WorkoutCard extends ConsumerWidget {
  const _WorkoutCard({
    required this.workout,
    required this.editable,
    this.lastDone,
  });

  final CustomWorkout workout;
  final bool editable;

  /// The last day a run of this definition completed (RFC-0008 §B.3).
  final DateTime? lastDone;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n.of(context);
    final confirmed = await showAzmDialog<bool>(
      context: context,
      builder: (dialogContext) => AzmDialog(
        title: l10n.cw1bDeleteTitle,
        message: l10n.cw1bDeleteBody,
        primaryLabel: l10n.cw1bDelete,
        primaryKey: const Key('custom-delete-confirm'),
        onPrimary: () => Navigator.of(dialogContext).pop(true),
        secondaryLabel: l10n.cw1bCancel,
        onSecondary: () => Navigator.of(dialogContext).pop(false),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(customWorkoutsControllerProvider.notifier)
          .delete(workout.id);
      messenger.showSnackBar(SnackBar(content: Text(l10n.cw1bDeleted)));
    } on AzmFailure catch (failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(failure.localizedMessage(l10n))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final summary = customWorkoutSummary(
      l10n,
      workout.items.length,
      estimateCustomWorkoutSeconds(
        workout.items.map((item) => (item.targetKind, item.targetValue)),
        workout.restSeconds,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
      child: AzmCard(
        key: Key('custom-card-${workout.id}'),
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          onTap: () =>
              context.push(AzmRoutes.customWorkoutPreviewLocation(workout.id)),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AzmTokens.spaceMd,
              AzmTokens.spaceSmMd,
              AzmTokens.spaceXs,
              AzmTokens.spaceSmMd,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(workout.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: AzmTokens.spaceXs),
                      Text(
                        summary,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: surfaces.mutedText,
                        ),
                      ),
                      if (lastDone != null)
                        Text(
                          l10n.rp2bBodyFocusLastTime(
                            (DateFormat.MMMd(
                              Localizations.localeOf(context).toLanguageTag(),
                            )..useNativeDigits = false).format(lastDone!),
                          ),
                          key: Key('custom-card-last-${workout.id}'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: surfaces.mutedText,
                          ),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<_CardAction>(
                  key: Key('custom-card-menu-${workout.id}'),
                  enabled: editable,
                  tooltip: l10n.cw1bMoreFor(workout.name),
                  icon: const Icon(Icons.more_vert),
                  onSelected: (action) => switch (action) {
                    _CardAction.edit => context.push(
                      AzmRoutes.customWorkoutEditLocation(workout.id),
                    ),
                    _CardAction.delete => _delete(context, ref),
                  },
                  itemBuilder: (_) => <PopupMenuEntry<_CardAction>>[
                    PopupMenuItem<_CardAction>(
                      key: const Key('custom-card-edit'),
                      value: _CardAction.edit,
                      child: Text(l10n.cw1bEdit),
                    ),
                    PopupMenuItem<_CardAction>(
                      key: const Key('custom-card-delete'),
                      value: _CardAction.delete,
                      child: Text(l10n.cw1bDelete),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
