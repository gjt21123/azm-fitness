import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/media/media_pilot.dart';
import '../../../core/media/media_resolver.dart';
import '../../../core/media/media_variant.dart';
import '../../../core/models/catalog.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../catalog/domain/placeholder_media.dart';
import '../domain/workout_plan.dart';

/// The image the workout screens show for [exercise]: its primary image,
/// else its first media item; null when it has none.
ExerciseMedia? workoutMediaOf(ExerciseReleaseSummary? exercise) {
  if (exercise == null) return null;
  return exercise.primaryImage ??
      (exercise.media.isEmpty ? null : exercise.media.first);
}

/// RFC-0011 §C.5 prefetch: when the player opens on a workout, fetch its
/// exercises' media for the viewer's variant in item order, the current
/// item first, then the ones before it (a resumed workout). Cached files
/// cost nothing; on mock builds nothing is read. Never awaited by the
/// player: a slow or failing download changes nothing on screen.
Future<void> prefetchWorkoutMedia(
  WidgetRef ref,
  WorkoutPlan plan, {
  int fromExerciseIndex = 0,
  bool reduceMotion = false,
}) {
  final ordered = <PlannedExercise>[
    ...plan.exercises.skip(fromExerciseIndex),
    ...plan.exercises.take(fromExerciseIndex),
  ];
  return ref.read(mediaResolverControllerProvider).prefetchExercises(<String>[
    for (final item in ordered) ?item.exercise?.exerciseId,
  ], reduceMotion: reduceMotion);
}

/// The light well behind exercise media (`AzmTokens.mediaWell`, d120), or
/// the dark card in the dark theme.
Color workoutMediaWell(BuildContext context) => AzmMediaSlot.wellColor(context);

/// AZM's own exercise media filling a slot of the reference layout (D-043,
/// D-046): the player's media area (d034), the rest screen's next-up card
/// (d035), the get-ready area (d031), the preview's thumbnails (d023) and
/// the info sheet's well (d130). DR2: every case is one [AzmMediaSlot] on the
/// light well (D-060 Q1), with the exercise's figure drawn without its
/// development frame; the reference's own illustrations are never used.
///
/// MEDIA1 (RFC-0011 §C.5): the slot carries the exercise's [AzmMediaKey],
/// so the app's resolver shows an approved slot file for the viewer's
/// variant, then `neutral`; only without one does the release's own media
/// show (a bundled placeholder, or a Storage image through a short-lived
/// signed URL, never persisted). A video asset, which needs a decoder this
/// build does not ship, shows the neutral figure like a missing asset. With
/// the development flag ([kAzmMediaPilot]) an ART3 pilot still stands in
/// for the slot file.
class WorkoutExerciseMedia extends ConsumerWidget {
  const WorkoutExerciseMedia({
    required this.exercise,
    super.key,
    this.borderRadius = BorderRadius.zero,
    this.padding = const EdgeInsets.all(AzmTokens.spaceMd),
    this.role = AzmMediaRole.thumbnail,
  });

  final ExerciseReleaseSummary? exercise;
  final BorderRadius borderRadius;
  final EdgeInsets padding;

  /// The slot's role for the resolver: a list or next-up still
  /// ([AzmMediaRole.thumbnail], [AzmMediaRole.poster]) or the player's and
  /// info sheet's [AzmMediaRole.loop] (its poster with reduce motion).
  final AzmMediaRole role;

  /// The neutral figure for an exercise with no usable media.
  static const AzmMediaFigure neutralFigure = AzmMediaFigure.asset(
    'assets/exercise_media/placeholder_jumping_jack.svg',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final media = workoutMediaOf(exercise);
    final key = exercise == null
        ? null
        : AzmMediaKey.exercise(exercise!.exerciseId, role: role);

    final pilot = pilotStillAsset(
      exercise?.exercise.slug,
      // Only the development build reads the viewer's model here.
      variant: kAzmMediaPilot
          ? ref.watch(mediaModelVariantProvider)
          : ModelVariant.female,
      role: role,
    );

    Widget slot({AzmMediaFigure? figure, Widget? child, String? label}) =>
        ClipRRect(
          borderRadius: borderRadius,
          child: ColoredBox(
            color: AzmMediaSlot.wellColor(context),
            child: Padding(
              padding: padding,
              child: AzmMediaSlot(
                mediaKey: key,
                figure: figure,
                figureFraction: 1,
                semanticLabel: label,
                fallback: child,
                child: pilot == null
                    ? null
                    : Image.asset(pilot, fit: BoxFit.contain),
              ),
            ),
          ),
        );
    Widget missing() =>
        slot(figure: neutralFigure, label: l10n.catalogMediaUnavailable);

    if (media == null || media.asset.mediaKind == MediaKind.video) {
      return missing();
    }
    final asset = media.asset;
    switch (asset.storageProvider) {
      case MediaStorageProvider.bundledPlaceholder:
        final path = bundledPlaceholderAsset(asset.placeholderKey);
        return path == null
            ? missing()
            : slot(
                figure: AzmMediaFigure.asset(path),
                label: l10n.catalogBundledPlaceholder(asset.placeholderKey!),
              );
      case MediaStorageProvider.unknown:
        return missing();
      case MediaStorageProvider.supabaseStorage:
        final url = ref.watch(exerciseMediaUrlProvider(asset));
        return url.when(
          loading: () => slot(
            child: const Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          error: (_, _) => missing(),
          data: (value) => value == null
              ? missing()
              : slot(
                  child: Image.network(
                    value,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        AzmMediaSlot(figure: neutralFigure, figureFraction: 1),
                  ),
                ),
        );
    }
  }
}
