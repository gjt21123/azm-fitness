import '../models/catalog.dart';
import '../ui/azm_media_slot.dart';

/// Development flag for the ART3 pilot media (RFC-0011 §C.4, ART3):
/// `--dart-define=AZM_MEDIA_PILOT=true`. Off in every other build: no pose
/// of the pilot is signed by a coach (MEDIA_SPEC §9), so a user never sees
/// it. A const, so release code paths drop it.
const bool kAzmMediaPilot = bool.fromEnvironment('AZM_MEDIA_PILOT');

/// The pilot stills bundled from `assets/exercise_media/pilot3d/`
/// (posters 512 and thumbnails 256, WebP; the MP4 loops and JPEG posters are
/// not bundled, MEDIA1-D04). Keyed by exercise slug; the
/// `female-uncovered` study variant is never wired.
const Map<String, Set<String>> kPilotStills = <String, Set<String>>{
  'bodyweight-squat': <String>{'poster'},
  'push-up': <String>{'poster'},
  'dead-bug': <String>{'poster', 'thumbnail'},
  'dumbbell-biceps-curl': <String>{'poster', 'thumbnail'},
  'kneeling-hip-flexor-stretch': <String>{'poster', 'thumbnail'},
  'resistance-band-lateral-raise': <String>{'poster', 'thumbnail'},
  'reverse-lunge': <String>{'poster', 'thumbnail'},
};

/// The bundled pilot still for [slug] in [variant] and [role], or null:
/// always null unless [enabled] (default [kAzmMediaPilot]). A loop slot gets
/// the poster (no decoder ships, MEDIA1-D03); a thumbnail slot falls back to
/// the poster.
String? pilotStillAsset(
  String? slug, {
  required ModelVariant variant,
  required AzmMediaRole role,
  bool enabled = kAzmMediaPilot,
}) {
  if (!enabled || slug == null) return null;
  final roles = kPilotStills[slug];
  if (roles == null) return null;
  final who = variant == ModelVariant.male ? 'male' : 'female';
  final wanted = role == AzmMediaRole.thumbnail && roles.contains('thumbnail')
      ? 'thumbnail'
      : 'poster';
  if (!roles.contains(wanted)) return null;
  return 'assets/exercise_media/pilot3d/${slug}__${who}__${wanted}__v02.webp';
}
