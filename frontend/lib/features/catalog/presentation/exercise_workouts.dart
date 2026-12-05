import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../paywall/application/premium_providers.dart';
import '../../programs/application/program_controller.dart';
import '../../programs/presentation/program_day_labels.dart';
import '../../programs/presentation/program_screens.dart'
    show programDetailLocation;
import '../../workout/presentation/workout_screens.dart'
    show freeWorkoutsLocation, workoutPreviewLocation;
import '../application/exercise_catalog_controller.dart';
import 'free_workout_screens.dart';

// ---------------------------------------------------------------------------
// D-028 (SF2b, DEF-08): the exercise detail's one action, "workouts with this
// exercise", listing the published workouts that contain it, each opening
// the preview it can actually be started from.
// ---------------------------------------------------------------------------

/// Where a workout of the D-028 list leads, and why.
enum ExerciseWorkoutKind {
  /// A day of the caller's active enrollment: its programme-day preview.
  yourProgram,

  /// A listed free workout: its free preview.
  free,

  /// A listed Premium free workout: Discover, where the lock and the paywall
  /// apply (SP1); the catalog never opens the paywall itself.
  freePremium,

  /// Scheduled only by programmes the caller is not following: the first
  /// such programme's detail, where they can start it.
  program,

  /// Nothing this build can open.
  none,
}

/// The destination of [workout], decided from reads the app already makes:
/// the active schedule first, then the free-workout listing, then the
/// programmes the D-028 read names. Within the schedule the first day not
/// yet completed wins. While [premiumLocks] is false (D-044: free access
/// holds, or is unknown) a Premium listing leads to its free preview like any
/// other. Pure, so it is unit-testable.
(ExerciseWorkoutKind, String?) exerciseWorkoutDestination(
  ExerciseWorkoutView workout, {
  ProgramSchedule? schedule,
  List<FreeWorkoutListing>? listings,
  bool premiumLocks = true,
}) {
  final days =
      schedule?.days
          .where((day) => day.day.workoutReleaseId == workout.workoutReleaseId)
          .toList(growable: false) ??
      const <ScheduleDay>[];
  if (days.isNotEmpty) {
    final day = days.firstWhere(
      (day) => !day.isCompleted,
      orElse: () => days.first,
    );
    return (
      ExerciseWorkoutKind.yourProgram,
      workoutPreviewLocation(day.day.id),
    );
  }
  for (final listing in listings ?? const <FreeWorkoutListing>[]) {
    if (listing.workoutReleaseId != workout.workoutReleaseId) continue;
    return premiumLocks && listing.isPremium
        ? (ExerciseWorkoutKind.freePremium, freeWorkoutsLocation)
        : (
            ExerciseWorkoutKind.free,
            AzmRoutes.freeWorkoutPreviewLocation(listing.workoutReleaseId),
          );
  }
  if (workout.programReleaseIds.isNotEmpty) {
    return (
      ExerciseWorkoutKind.program,
      programDetailLocation(workout.programReleaseIds.first),
    );
  }
  return (ExerciseWorkoutKind.none, null);
}

/// The detail's D-028 action: the list in a theme bottom sheet. A row closes
/// the sheet with its location, which the detail then pushes from its own
/// context, so Back returns to the detail.
Future<void> showWorkoutsWithExercise(
  BuildContext context,
  String exerciseReleaseId,
) async {
  final location = await showAzmBottomSheet<String>(
    context: context,
    builder: (sheetContext) =>
        WorkoutsWithExerciseSheet(exerciseReleaseId: exerciseReleaseId),
  );
  if (location != null && context.mounted) {
    unawaited(context.push(location));
  }
}

/// The sheet's content: loading, error with retry, empty, or one row per
/// workout. Public for widget tests.
class WorkoutsWithExerciseSheet extends ConsumerWidget {
  const WorkoutsWithExerciseSheet({required this.exerciseReleaseId, super.key});

  final String exerciseReleaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final workouts = ref.watch(workoutsWithExerciseProvider(exerciseReleaseId));
    // The two context reads only refine where a row leads; while one loads
    // or after it fails the row falls to its next destination, so neither
    // ever blocks the list.
    final schedule = ref.watch(programScheduleProvider).valueOrNull;
    final listings = ref.watch(freeWorkoutListingsProvider(locale)).valueOrNull;
    final premiumLocks = ref.watch(premiumSurfacesVisibleProvider);
    return AzmBottomSheetScaffold(
      bodyKey: const Key('exercise-workouts-sheet'),
      title: l10n.coreFixWorkoutsWithExercise,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        ...workouts.when(
          loading: () => <Widget>[
            Center(
              key: const Key('exercise-workouts-loading'),
              child: Padding(
                padding: const EdgeInsets.all(AzmTokens.spaceLg),
                // QA2-F17: a spoken name for the spinner.
                child: CircularProgressIndicator(
                  semanticsLabel: l10n.stateLoading,
                ),
              ),
            ),
          ],
          error: (error, _) => <Widget>[
            Text(
              l10n.coreFixWorkoutsWithExerciseError,
              key: const Key('exercise-workouts-error'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            Text(
              (error is AzmFailure
                      ? error
                      : const AzmFailure(kind: AzmErrorKind.unknown))
                  .localizedMessage(l10n),
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            FilledButton(
              onPressed: () => ref.invalidate(
                workoutsWithExerciseProvider(exerciseReleaseId),
              ),
              child: Text(l10n.actionRetry),
            ),
          ],
          data: (rows) => rows.isEmpty
              ? <Widget>[
                  Text(
                    l10n.coreFixWorkoutsWithExerciseEmpty,
                    key: const Key('exercise-workouts-empty'),
                  ),
                ]
              : <Widget>[
                  for (final workout in rows)
                    _WorkoutRow(
                      workout: workout,
                      destination: exerciseWorkoutDestination(
                        workout,
                        schedule: schedule,
                        listings: listings,
                        premiumLocks: premiumLocks,
                      ),
                    ),
                ],
        ),
      ],
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow({required this.workout, required this.destination});

  final ExerciseWorkoutView workout;
  final (ExerciseWorkoutKind, String?) destination;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final (kind, location) = destination;
    final seconds = workout.estimatedDurationSeconds;
    final subtitle = <String>[
      if (seconds != null) l10n.coreFixWorkoutMinutes(workoutMinutes(seconds)),
      switch (kind) {
        ExerciseWorkoutKind.yourProgram => l10n.coreFixWorkoutInYourProgram,
        ExerciseWorkoutKind.free => l10n.coreFixWorkoutFree,
        ExerciseWorkoutKind.freePremium => l10n.freeWorkoutPremium,
        ExerciseWorkoutKind.program => l10n.coreFixWorkoutInProgram,
        ExerciseWorkoutKind.none => '',
      },
    ].where((part) => part.isNotEmpty).join(' · ');
    return ListTile(
      key: Key('exercise-workout-${workout.workoutReleaseId}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        kind == ExerciseWorkoutKind.freePremium
            ? Icons.lock_outline
            : Icons.fitness_center,
        color: context.azmSurfaces.accent,
      ),
      title: Text(workout.title ?? l10n.screenWorkoutPreview),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: location == null
          ? null
          : Icon(Icons.chevron_right, color: context.azmSurfaces.mutedText),
      enabled: location != null,
      onTap: location == null
          ? null
          : () => Navigator.of(context).pop(location),
    );
  }
}
