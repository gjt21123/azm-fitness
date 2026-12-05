import 'package:flutter/foundation.dart';

import '../models/catalog.dart';
import '../ui/azm_media_slot.dart';

/// The slot rows' role column, for both tables: `exercise_media_slots`
/// (`media_role`: `primary_image`, `primary_video`, `thumbnail`, `poster`)
/// and `content_media_slots` (`content_media_role`: `hero`, `card_figure`,
/// `row_image`, `banner`), data-access 1.8.0 and 1.12.0.
String wireRoleOf(AzmMediaRole role) => switch (role) {
  AzmMediaRole.hero => 'hero',
  AzmMediaRole.cardFigure => 'card_figure',
  AzmMediaRole.rowImage => 'row_image',
  AzmMediaRole.banner => 'banner',
  AzmMediaRole.thumbnail => 'thumbnail',
  AzmMediaRole.poster => 'poster',
  AzmMediaRole.loop => 'primary_video',
};

/// One approved file bound to a subject: its variant, its role on the wire
/// and its Storage object (bucket `exercise-media`). Paths carry `-vNN`, so
/// the file at a path never changes (RFC-0011 §C.5).
@immutable
class MediaSlotFile {
  const MediaSlotFile({
    required this.variant,
    required this.role,
    required this.objectPath,
    required this.kind,
  });

  /// One `exercise_media_slots` or `content_media_slots` row with its
  /// `asset:media_assets(object_path,media_kind,…)` embed; null when the row
  /// has no Storage object (a placeholder asset is never slotted).
  static MediaSlotFile? fromRow(Map<String, dynamic> row) {
    final asset = row['asset'];
    if (asset is! Map<String, dynamic>) return null;
    final path = asset['object_path'];
    final role = row['media_role'];
    if (path is! String || path.isEmpty || role is! String) return null;
    return MediaSlotFile(
      variant: switch (row['model_variant']) {
        'male' => ModelVariant.male,
        'female' => ModelVariant.female,
        'neutral' || null => ModelVariant.neutral,
        _ => ModelVariant.unknown,
      },
      role: role,
      objectPath: path,
      kind: switch (asset['media_kind']) {
        'video' => MediaKind.video,
        'image' => MediaKind.image,
        _ => MediaKind.unknown,
      },
    );
  }

  final ModelVariant variant;

  /// The wire role (`poster`, `primary_video`, `hero`, …).
  final String role;
  final String objectPath;
  final MediaKind kind;

  bool get isVideo => kind == MediaKind.video;

  Map<String, Object?> toJson() => <String, Object?>{
    'model_variant': variant.name,
    'media_role': role,
    'asset': <String, Object?>{
      'object_path': objectPath,
      'media_kind': kind.name,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is MediaSlotFile &&
      other.variant == variant &&
      other.role == role &&
      other.objectPath == objectPath &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(variant, role, objectPath, kind);

  @override
  String toString() => 'MediaSlotFile(${variant.name}/$role: $objectPath)';
}

/// The roles to try for [role], best first. A loop falls back to its poster
/// (MEDIA_SPEC: a variant with a video has a poster) and the poster to the
/// thumbnail; a thumbnail may use the poster (a larger file of the same
/// frame). Content roles have no stand-in: a hero is never a row image.
List<String> roleChainOf(AzmMediaRole role, {required bool motion}) =>
    switch (role) {
      AzmMediaRole.loop =>
        motion
            ? const <String>['primary_video', 'poster', 'thumbnail']
            : const <String>['poster', 'thumbnail'],
      AzmMediaRole.poster => const <String>['poster', 'thumbnail'],
      AzmMediaRole.thumbnail => const <String>['thumbnail', 'poster'],
      _ => <String>[wireRoleOf(role)],
    };

/// Whether a slot that asks for a loop may move: never with the system's
/// reduce-motion setting (RFC-0011 §C.5), and only when this build can play
/// a loop at all.
bool mediaMayMove({required bool reduceMotion, required bool canPlayLoops}) =>
    canPlayLoops && !reduceMotion;

/// The candidate files for one slot, best first (RFC-0011 §C.5): for each
/// role in [roleChainOf], the viewer's [variant], then `neutral`. A video
/// row is only a candidate for the `primary_video` role and an image row
/// only for the others. Empty when nothing is bound, which is every slot
/// until the ART4 batches are imported: the caller shows DR2's placeholder.
List<MediaSlotFile> candidateFiles(
  List<MediaSlotFile> files, {
  required AzmMediaRole role,
  required ModelVariant variant,
  required bool motion,
}) {
  final out = <MediaSlotFile>[];
  for (final wire in roleChainOf(role, motion: motion)) {
    for (final wanted in <ModelVariant>{variant, ModelVariant.neutral}) {
      for (final file in files) {
        if (file.role != wire || file.variant != wanted) continue;
        final video = wire == 'primary_video';
        if (video != file.isVideo) continue;
        if (!video && file.kind != MediaKind.image) continue;
        out.add(file);
      }
    }
  }
  return out;
}
