import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/presentation/exercise_info_sheet.dart';
import '../../workout/presentation/workout_common.dart';
import '../../workout/presentation/workout_labels.dart';
import '../../workout/presentation/workout_media.dart';
import '../../workout/presentation/workout_screens.dart';
import '../../workout/presentation/workout_settings_sheet.dart';
import '../application/custom_workouts_controller.dart';

// ---------------------------------------------------------------------------
// CW1b-2 (RFC-0008 §D.10): the custom preview. RP3b's preview layout
// (1.8.0 `p093`/`p022`: the dark hero under the white sheet, the title with
// the workout-settings icon, the stats line, "Exercises" with "Edit ›", the
// rows and Start, inline then pinned (PF1)) with one «تدريب» section, the permanent
// "Built by you · not coach-reviewed" line (§B.5) and no drag handles or ⇄:
// the order and the exercises are the definition's, changed in the builder
// (§C.6, one source of truth). Never captured in 1.8.0 [WIREFRAME].
// ---------------------------------------------------------------------------

/// The definition [customWorkoutId] names, resolved against the custom
/// library in the content locale (its device copy offline, so a run starts
/// without a network). An item whose exercise left the library is marked
/// "No longer available" and Start stays disabled until it is removed.
class CustomWorkoutPreviewScreen extends ConsumerWidget {
  const CustomWorkoutPreviewScreen({required this.customWorkoutId, super.key});

  /// Null when the route was opened without an id.
  final String? customWorkoutId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final list = ref.watch(customWorkoutsControllerProvider);
    final library = ref.watch(customLibraryProvider(locale));

    Future<void> retry() async {
      ref.invalidate(customLibraryProvider(locale));
      await ref.read(customWorkoutsControllerProvider.notifier).refresh();
    }

    if (list.hasError || library.hasError) {
      return _StateScaffold(
        child: WorkoutErrorState(
          key: const Key('custom-preview-error'),
          error: list.error ?? library.error,
          onRetry: retry,
        ),
      );
    }
    final view = list.valueOrNull;
    final entries = library.valueOrNull;
    if (view == null || entries == null) {
      return const _StateScaffold(
        child: WorkoutLoading(key: Key('custom-preview-loading')),
      );
    }
    final id = customWorkoutId;
    final workout = id == null ? null : view.byId(id);
    if (workout == null) {
      // Deleted here, on another device, or never this user's (§B.3).
      return _StateScaffold(
        child: WorkoutMessageState(
          key: const Key('custom-preview-missing'),
          icon: Icons.search_off,
          message: l10n.cw1b2WorkoutDeleted,
          actionLabel: l10n.cw1bListTitle,
          onAction: () => context.go(AzmRoutes.customWorkoutsPath),
        ),
      );
    }
    return _PreviewContent(
      workout: workout,
      library: entries,
      offline: view.offline || entries.offline,
    );
  }
}

class _StateScaffold extends StatelessWidget {
  const _StateScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppL10n.of(context).screenWorkoutPreview)),
      body: SafeArea(child: child),
    );
  }
}

class _PreviewContent extends ConsumerWidget {
  const _PreviewContent({
    required this.workout,
    required this.library,
    required this.offline,
  });

  final CustomWorkout workout;
  final CustomLibraryView library;
  final bool offline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final active = ref.watch(activeWorkoutControllerProvider);
    final byExercise = <String, CustomLibraryEntry>{
      for (final entry in library.entries) entry.exerciseId: entry,
    };
    final available = workout.items.every(
      (item) => byExercise.containsKey(item.exerciseId),
    );
    final minutes =
        (estimateCustomWorkoutSeconds(
                  workout.items.map(
                    (item) => (item.targetKind, item.targetValue),
                  ),
                  workout.restSeconds,
                ) /
                60)
            .ceil();
    // The info sheet walks the rows that still name an exercise.
    final infoEntries = <ExerciseInfoEntry>[];
    final infoIndex = <int, int>{};
    for (final (index, item) in workout.items.indexed) {
      final entry = byExercise[item.exerciseId];
      if (entry == null) continue;
      infoIndex[index] = infoEntries.length;
      infoEntries.add(
        ExerciseInfoEntry(exercise: entry.release, item: _snapshotOf(item)),
      );
    }

    // CW1b2-F04 / PF1-D01: the shared layout gives the custom preview the
    // inline Start (pinned once scrolled) and ⋮ "Edit plan", which opens the
    // builder like "Edit ›" (online only, §C.6). It has no level (a user's
    // own list) and keeps "Built by you".
    final onEdit = offline
        ? null
        : () => context.push(AzmRoutes.customWorkoutEditLocation(workout.id));
    return WorkoutPreviewLayout(
      scrollKey: const Key('custom-preview'),
      footerKey: const Key('custom-preview-footer'),
      title: workout.name,
      onEditPlan: onEdit,
      header: (action) => _Header(
        workout: workout,
        minutes: minutes,
        action: action,
        onEdit: onEdit,
      ),
      action: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!available && active == null)
            Padding(
              padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
              child: Text(
                l10n.cw1b2PreviewUnavailableNote,
                key: const Key('custom-preview-unavailable-note'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          WorkoutPreviewFooterAction(
            workout: active,
            startEnabled: available,
            isSameWorkout: (current) =>
                current.session.isCustom &&
                current.session.customWorkoutId == workout.id,
            // PRG1 (RFC-0010 §C.5): a partial run of this definition.
            resumeMatch: (session) => session.customWorkoutId == workout.id,
            onStart: () async {
              await ref
                  .read(activeWorkoutControllerProvider.notifier)
                  .startCustom(
                    definition: workout,
                    library: byExercise,
                    contentLocale: ref.read(activeContentLocaleProvider),
                  );
              if (context.mounted) context.go(workoutPlayerLocation);
            },
          ),
        ],
      ),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Container(
            key: const Key('custom-preview-section-training'),
            constraints: const BoxConstraints(minHeight: 46),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsetsDirectional.only(start: 19, end: 19),
            child: Semantics(
              header: true,
              child: Text(
                l10n.rp3bSectionTraining,
                style: theme.textTheme.titleMedium,
              ),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: workout.items.length,
          itemBuilder: (context, index) {
            final item = workout.items[index];
            final entry = byExercise[item.exerciseId];
            final info = infoIndex[index];
            return _Row(
              index: index,
              item: item,
              entry: entry,
              onOpen: info == null
                  ? null
                  : () => showExerciseInfoSheet(
                      context,
                      entries: infoEntries,
                      index: info,
                      navigable: true,
                    ),
            );
          },
        ),
      ],
    );
  }
}

/// The row's target as the server will snapshot it.
ItemSnapshot _snapshotOf(CustomWorkoutItem item) =>
    PrescriptionSnapshot.fromJson(
      customSnapshotPrescription(
        sortOrder: item.sortOrder,
        targetKind: item.targetKind,
        targetValue: item.targetValue,
        restSeconds: 0,
      ),
    ).item;

/// The top of the white sheet: the name (28 bold, the user's own text) with
/// the workout-settings icon, the "Built by you · not coach-reviewed" line,
/// the stats line (minutes · exercises, PF1's order; no level), the inline
/// Start (PF1), then "Exercises" with "Edit ›".
class _Header extends StatelessWidget {
  const _Header({
    required this.workout,
    required this.minutes,
    required this.action,
    required this.onEdit,
  });

  final CustomWorkout workout;
  final int minutes;
  final Widget action;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(19, 8, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      workout.name,
                      key: const Key('custom-preview-title'),
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const Key('custom-preview-settings'),
                tooltip: l10n.rp3bSettingsSheetTitle,
                icon: const Icon(Icons.tune),
                onPressed: () => showWorkoutSettingsSheet(context),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: Row(
              children: <Widget>[
                Icon(Icons.info_outline, size: 18, color: surfaces.mutedText),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.cw1b2PreviewBuiltBy,
                    key: const Key('custom-preview-built-by'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: WorkoutPreviewStats(
              minutes: minutes,
              exercises: workout.items.length,
              exercisesKey: const Key('custom-preview-summary'),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: action,
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.rp3bPreviewExercisesTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (onEdit != null)
                TextButton(
                  key: const Key('custom-preview-edit'),
                  style: TextButton.styleFrom(foregroundColor: surfaces.accent),
                  onPressed: onEdit,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(l10n.rp3bPreviewEdit),
                      Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `p022`'s row without the handle and ⇄ (101 dp): the 91 × 79 dp media,
/// 13 dp, the name (17 bold, Latin in capitals) and the target in grey; an
/// exercise that left the library reads "No longer available" in the error
/// colour and opens nothing.
class _Row extends StatelessWidget {
  const _Row({
    required this.index,
    required this.item,
    required this.entry,
    required this.onOpen,
  });

  final int index;
  final CustomWorkoutItem item;
  final CustomLibraryEntry? entry;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final exercise = entry?.release;
    final compact = compactTarget(l10n, _snapshotOf(item));
    // "×12" stays left to right inside an Arabic line (an isolate).
    final target = rtl ? '\u2066$compact\u2069' : compact;
    return Material(
      color: surfaces.card,
      child: InkWell(
        key: Key('custom-preview-item-$index'),
        onTap: onOpen,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 101),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(19, 11, 19, 11),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 91,
                  height: 79,
                  child: WorkoutExerciseMedia(
                    exercise: exercise,
                    padding: const EdgeInsets.all(AzmTokens.spaceXs),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: surfaces.divider),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            exercise == null
                                ? l10n.workoutExerciseFallback
                                : displayExerciseName(exercise.displayName),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AzmTokens.spaceXs),
                          if (exercise == null)
                            Text(
                              l10n.cw1bUnavailable,
                              key: Key('custom-preview-unavailable-$index'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            )
                          else
                            Text(
                              target,
                              key: Key('custom-preview-target-$index'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: surfaces.mutedText,
                              ),
                            ),
                        ],
                      ),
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
