/// The catalog reads decode enum columns into Dart enums rather than bare
/// strings, using the **Client-visible enum values** table of
/// `contracts/backend/data-access.v1.md` 1.0.2.
///
/// Every read enum here carries an `unknown` member and every field that uses
/// one declares `unknownEnumValue`. The contract says adding a value is a
/// minor bump, so an unrecognised value is data this build cannot render yet,
/// not a decode failure that would blank the whole catalog. The write-side
/// enums (`profiles.fitness_level`, `unit_system`) deliberately have no
/// `unknown` member: the app must never send a value it does not understand,
/// so `FitnessLevel` in `profile.dart` stays closed and this file declares its
/// own read-side [ExerciseDifficulty] (S12-D02).
library;

import 'package:json_annotation/json_annotation.dart';

part 'catalog.g.dart';

/// `exercise_releases.difficulty` (`fitness_level`), read side.
enum ExerciseDifficulty {
  @JsonValue('beginner')
  beginner,
  @JsonValue('intermediate')
  intermediate,
  @JsonValue('advanced')
  advanced,

  /// A value added to `fitness_level` after this build shipped.
  unknown;

  /// The wire value, for a server-side `difficulty=eq.` filter.
  String? get wireValue => switch (this) {
    ExerciseDifficulty.beginner => 'beginner',
    ExerciseDifficulty.intermediate => 'intermediate',
    ExerciseDifficulty.advanced => 'advanced',
    ExerciseDifficulty.unknown => null,
  };

  /// The three values a filter may offer, in the contract's order.
  static const List<ExerciseDifficulty> filterable = <ExerciseDifficulty>[
    ExerciseDifficulty.beginner,
    ExerciseDifficulty.intermediate,
    ExerciseDifficulty.advanced,
  ];
}

/// `exercise_muscles.role` (`muscle_role`).
enum MuscleRole {
  @JsonValue('primary')
  primary,
  @JsonValue('secondary')
  secondary,
  unknown,
}

/// `exercise_equipment.requirement` (`equipment_requirement`).
enum EquipmentRequirement {
  @JsonValue('required')
  required,
  @JsonValue('optional')
  optional,
  unknown,
}

/// `exercise_media.media_role` (`media_role`).
enum MediaRole {
  @JsonValue('primary_image')
  primaryImage,
  @JsonValue('primary_video')
  primaryVideo,
  @JsonValue('thumbnail')
  thumbnail,

  /// A video's still frame (data-access 1.8.0, RFC-0009 M7).
  @JsonValue('poster')
  poster,
  unknown,
}

/// `media_assets.media_kind` (`media_kind`).
enum MediaKind {
  @JsonValue('image')
  image,
  @JsonValue('video')
  video,
  unknown,
}

/// `media_assets.storage_provider` (data access contract v1, "Media").
enum MediaStorageProvider {
  /// Request a signed URL for `object_path` in bucket `exercise-media`.
  @JsonValue('supabase_storage')
  supabaseStorage,

  /// Load the bundled asset named by `placeholder_key`. Development only.
  @JsonValue('bundled_placeholder')
  bundledPlaceholder,

  /// A provider this build has no rule for. It never resolves to a URL and
  /// never loads a local file; the UI shows its unavailable state.
  unknown,
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class MediaAsset {
  const MediaAsset({
    required this.storageProvider,
    required this.mediaKind,
    this.objectPath,
    this.placeholderKey,
    this.mimeType,
  });

  factory MediaAsset.fromJson(Map<String, dynamic> json) =>
      _$MediaAssetFromJson(json);

  @JsonKey(unknownEnumValue: MediaStorageProvider.unknown)
  final MediaStorageProvider storageProvider;
  final String? objectPath;
  final String? placeholderKey;
  @JsonKey(unknownEnumValue: MediaKind.unknown)
  final MediaKind mediaKind;
  final String? mimeType;

  /// Signed URLs are never stored, so the app resolves media at render time.
  /// Only `supabase_storage` needs one: a bundled placeholder is local and an
  /// unknown provider is not resolved at all.
  bool get needsSignedUrl =>
      storageProvider == MediaStorageProvider.supabaseStorage;

  Map<String, dynamic> toJson() => _$MediaAssetToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseMedia {
  const ExerciseMedia({required this.mediaRole, required this.asset});

  factory ExerciseMedia.fromJson(Map<String, dynamic> json) =>
      _$ExerciseMediaFromJson(json);

  @JsonKey(unknownEnumValue: MediaRole.unknown)
  final MediaRole mediaRole;
  final MediaAsset asset;

  Map<String, dynamic> toJson() => _$ExerciseMediaToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class CodeRef {
  const CodeRef({required this.code});

  factory CodeRef.fromJson(Map<String, dynamic> json) =>
      _$CodeRefFromJson(json);

  final String code;

  Map<String, dynamic> toJson() => _$CodeRefToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseMuscle {
  const ExerciseMuscle({required this.role, required this.muscleGroup});

  factory ExerciseMuscle.fromJson(Map<String, dynamic> json) =>
      _$ExerciseMuscleFromJson(json);

  @JsonKey(unknownEnumValue: MuscleRole.unknown)
  final MuscleRole role;
  final CodeRef muscleGroup;

  Map<String, dynamic> toJson() => _$ExerciseMuscleToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseEquipment {
  const ExerciseEquipment({required this.requirement, required this.equipment});

  factory ExerciseEquipment.fromJson(Map<String, dynamic> json) =>
      _$ExerciseEquipmentFromJson(json);

  @JsonKey(unknownEnumValue: EquipmentRequirement.unknown)
  final EquipmentRequirement requirement;
  final CodeRef equipment;

  Map<String, dynamic> toJson() => _$ExerciseEquipmentToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class SlugRef {
  const SlugRef({required this.slug, this.mediaKey});

  factory SlugRef.fromJson(Map<String, dynamic> json) =>
      _$SlugRefFromJson(json);

  final String slug;

  /// `exercises.media_key` (`ex-NNNN`, data-access 1.8.0): the stable media
  /// identity. Null when the read did not select it.
  @JsonKey(includeIfNull: false)
  final String? mediaKey;

  Map<String, dynamic> toJson() => _$SlugRefToJson(this);
}

/// One `exercise_alternatives` row. `alternativeExerciseId` names an
/// **exercise**, not a release. Since `data-access.v1.md` 1.2.3 (SF2c,
/// DEF-07) the detail and workout reads embed that exercise as [alternative]
/// with its published release, so the client can name it and substitute it
/// without a second read.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseAlternative {
  const ExerciseAlternative({
    required this.sortOrder,
    required this.alternativeExerciseId,
    this.alternative,
  });

  factory ExerciseAlternative.fromJson(Map<String, dynamic> json) =>
      _$ExerciseAlternativeFromJson(json);

  final int sortOrder;
  final String alternativeExerciseId;

  /// Null when the read did not embed the alternative exercise.
  @JsonKey(includeIfNull: false)
  final AlternativeExercise? alternative;

  /// The alternative's published release, or null when it has none (the
  /// embed filters `releases.status=eq.published`, and an exercise has at
  /// most one published release). `start_workout` accepts only such an
  /// alternative (`rpc-workout-runtime.v1.md` step 8).
  ExerciseReleaseSummary? get publishedRelease {
    final releases = alternative?.releases;
    return releases == null || releases.isEmpty ? null : releases.first;
  }

  Map<String, dynamic> toJson() => _$ExerciseAlternativeToJson(this);
}

/// The `exercises` row an alternative names, with its published release
/// (`exercise_releases!exercise_releases_exercise_id_fkey`) in the locale.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class AlternativeExercise {
  const AlternativeExercise({
    required this.slug,
    this.releases = const <ExerciseReleaseSummary>[],
  });

  factory AlternativeExercise.fromJson(Map<String, dynamic> json) =>
      _$AlternativeExerciseFromJson(json);

  final String slug;
  final List<ExerciseReleaseSummary> releases;

  Map<String, dynamic> toJson() => _$AlternativeExerciseToJson(this);
}

/// One embedded translation row, already filtered to the active locale.
///
/// [instructionSteps] and [coachingCues] are `null` when the query did not ask
/// for them — the catalog list does not — and a list when it did. An empty
/// list therefore means "the detail read returned no cues", which is different
/// from "this read never selected them".
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseTranslation {
  const ExerciseTranslation({
    required this.name,
    this.summary,
    this.instructionSteps,
    this.coachingCues,
    this.searchText,
  });

  factory ExerciseTranslation.fromJson(Map<String, dynamic> json) =>
      _$ExerciseTranslationFromJson(json);

  final String name;
  final String? summary;
  @JsonKey(includeIfNull: false)
  final List<String>? instructionSteps;
  @JsonKey(includeIfNull: false)
  final List<String>? coachingCues;

  /// `search_text` (data-access 1.8.0): the name, summary and search aliases
  /// already normalised by [normalizeCatalogSearch]'s rule. Null when the
  /// read did not select it; empty on a row the import has not written.
  @JsonKey(includeIfNull: false)
  final String? searchText;

  Map<String, dynamic> toJson() => _$ExerciseTranslationToJson(this);
}

/// A published `exercise_releases` row as the catalog and detail queries
/// return it.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseReleaseSummary {
  const ExerciseReleaseSummary({
    required this.id,
    required this.exerciseId,
    required this.releaseNumber,
    required this.difficulty,
    required this.exercise,
    this.translations = const <ExerciseTranslation>[],
    this.muscles = const <ExerciseMuscle>[],
    this.equipment = const <ExerciseEquipment>[],
    this.media = const <ExerciseMedia>[],
    this.alternatives,
    this.perSide,
    this.hold = false,
  });

  factory ExerciseReleaseSummary.fromJson(Map<String, dynamic> json) =>
      _$ExerciseReleaseSummaryFromJson(json);

  final String id;
  final String exerciseId;
  final int releaseNumber;
  @JsonKey(unknownEnumValue: ExerciseDifficulty.unknown)
  final ExerciseDifficulty difficulty;
  final SlugRef exercise;
  final List<ExerciseTranslation> translations;
  final List<ExerciseMuscle> muscles;
  final List<ExerciseEquipment> equipment;
  final List<ExerciseMedia> media;

  /// `null` on a list read, which does not select the embed.
  @JsonKey(includeIfNull: false)
  final List<ExerciseAlternative>? alternatives;

  /// `per_side` (data-access 1.7.0): the target is done on each side. Null
  /// when the read did not select it.
  @JsonKey(includeIfNull: false)
  final bool? perSide;

  /// `exercise_releases.hold` (data-access 1.11.0, D-058): a static hold,
  /// played for time. Every `exercise_releases` read selects it (HLD1); the
  /// column is `not null default false`, so an absent key decodes `false`.
  @JsonKey(defaultValue: false)
  final bool hold;

  /// The alternatives that can be named and substituted — those with a
  /// published release — in `sort_order`, as their published releases.
  List<ExerciseReleaseSummary> get namedAlternatives {
    final rows = <ExerciseAlternative>[
      ...?alternatives?.where((row) => row.publishedRelease != null),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return rows.map((row) => row.publishedRelease!).toList(growable: false);
  }

  /// Publication requires both locales, so a published release always carries
  /// the requested translation (`data-access.v1.md` 1.0.3, "Locale"). The slug
  /// is a defensive last resort for a shape the server should never produce,
  /// not a supported degraded mode.
  String get displayName =>
      translations.isEmpty ? exercise.slug : translations.first.name;

  ExerciseTranslation? get translation =>
      translations.isEmpty ? null : translations.first;

  /// The image the card and the detail header show, if the release has one.
  ExerciseMedia? get primaryImage {
    for (final item in media) {
      if (item.mediaRole == MediaRole.primaryImage) return item;
    }
    return null;
  }

  /// Equipment that assists a movement without adding a selectable external
  /// weight (SF3-A3): a mat, a fixed surface, a pull-up bar, a band and a
  /// rope carry no kg/lb value the player's load stepper could show.
  static const Set<String> _noExternalLoadEquipmentCodes = <String>{
    'mat',
    'chair',
    'bench',
    'pull_up_bar',
    'resistance_band',
    'jump_rope',
  };

  /// Whether a set of this exercise can carry an external load (SF3-A3): any
  /// equipment outside [_noExternalLoadEquipmentCodes], for example
  /// `dumbbells` or `kettlebell`. No equipment, or only equipment from that
  /// set, is bodyweight. `record_set_logs.load_kg` stays optional either way,
  /// so this is a player display rule, not a server one.
  bool get hasExternalLoad => equipment.any(
    (item) => !_noExternalLoadEquipmentCodes.contains(item.equipment.code),
  );

  Map<String, dynamic> toJson() => _$ExerciseReleaseSummaryToJson(this);
}

/// One catalog request: the search term and the three filters, plus the page
/// window. Every field is applied by the server (`data-access.v1.md` 1.0.3,
/// "Catalog list query semantics").
class CatalogQuery {
  const CatalogQuery({
    required this.locale,
    this.search,
    this.difficulty,
    this.muscleCode,
    this.equipmentCode,
    this.offset = 0,
    this.limit = 20,
  });

  final String locale;

  /// The raw term as typed. Use [normalizedSearch], which is what both
  /// backends actually match on.
  final String? search;
  final ExerciseDifficulty? difficulty;
  final String? muscleCode;
  final String? equipmentCode;
  final int offset;
  final int limit;

  /// The term both backends match on: trimmed, with the `LIKE` metacharacters
  /// removed, and `null` when nothing usable is left.
  ///
  /// `%` and `_` reach SQL `LIKE` unchanged and `*` is PostgREST's own
  /// spelling of `%`, so a user typing one of them would silently select the
  /// whole catalog. They cannot be escaped: S12 sent `\%` and `\_` to the
  /// development project and both still behaved as wildcards, so the client
  /// removes them instead of pretending an escape works. Removing them here,
  /// rather than in `SupabaseBackend`, is what keeps a mock-backed test and a
  /// live call searching for the same string.
  ///
  /// Since data-access 1.8.0 the term is also normalised with the rule the
  /// import wrote `search_text` with ([normalizeCatalogSearch]), because that
  /// column is what both backends match.
  String? get normalizedSearch {
    final stripped = normalizeCatalogSearch(
      search?.replaceAll(_likeMetacharacters, '') ?? '',
    );
    return stripped.isEmpty ? null : stripped;
  }

  bool get hasSearch => normalizedSearch != null;

  /// Backslash, `%`, `_` and `*`.
  static final RegExp _likeMetacharacters = RegExp(r'[\\%_*]');
}

/// data-access 1.8.0's search normalisation, the rule
/// `private.search_normalize` wrote `exercise_translations.search_text` with
/// (RFC-0009 §C.3.6): lower-case; tashkīl (U+064B–U+065F, U+0670) and tatweel
/// (U+0640) removed; أ, إ, آ → ا; ى → ي; ة → ه; whitespace runs collapsed to
/// one space and trimmed. A query normalised any other way would miss rows.
String normalizeCatalogSearch(String value) {
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().runes) {
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 ||
        rune == 0x0640) {
      continue;
    }
    buffer.writeCharCode(switch (rune) {
      0x0622 || 0x0623 || 0x0625 => 0x0627,
      0x0649 => 0x064A,
      0x0629 => 0x0647,
      _ => rune,
    });
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// `exercise_media_slots.model_variant` (data-access 1.8.0).
enum ModelVariant {
  @JsonValue('neutral')
  neutral,
  @JsonValue('male')
  male,
  @JsonValue('female')
  female,
  unknown,
}

/// One `exercise_media_slots` row (data-access 1.8.0, RFC-0009 §F): an
/// approved file bound to the **stable** exercise, never to a release.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ExerciseMediaSlot {
  const ExerciseMediaSlot({
    required this.modelVariant,
    required this.mediaRole,
    required this.asset,
  });

  factory ExerciseMediaSlot.fromJson(Map<String, dynamic> json) =>
      _$ExerciseMediaSlotFromJson(json);

  @JsonKey(unknownEnumValue: ModelVariant.unknown)
  final ModelVariant modelVariant;
  @JsonKey(unknownEnumValue: MediaRole.unknown)
  final MediaRole mediaRole;
  final MediaAsset asset;

  Map<String, dynamic> toJson() => _$ExerciseMediaSlotToJson(this);
}

/// The still image a screen shows for [release] (RFC-0009 §F, data-access
/// 1.8.0): an approved slot for [variant], then the `neutral` slot, then the
/// release's own placeholder ([ExerciseReleaseSummary.primaryImage], else
/// its first media). Within a variant the roles rank `primary_image`,
/// `poster`, `thumbnail`; a video slot is skipped because the screens show
/// stills. Null when nothing is left.
ExerciseMedia? resolveExerciseImage(
  ExerciseReleaseSummary release, {
  List<ExerciseMediaSlot> slots = const <ExerciseMediaSlot>[],
  ModelVariant variant = ModelVariant.neutral,
}) {
  const roles = <MediaRole>[
    MediaRole.primaryImage,
    MediaRole.poster,
    MediaRole.thumbnail,
  ];
  for (final wanted in <ModelVariant>{variant, ModelVariant.neutral}) {
    for (final role in roles) {
      for (final slot in slots) {
        if (slot.modelVariant == wanted &&
            slot.mediaRole == role &&
            slot.asset.mediaKind == MediaKind.image) {
          return ExerciseMedia(mediaRole: role, asset: slot.asset);
        }
      }
    }
  }
  return release.primaryImage ??
      (release.media.isEmpty ? null : release.media.first);
}

/// One catalog page plus the metadata `Prefer: count=exact` returns.
class CatalogPage {
  const CatalogPage({
    required this.releases,
    required this.total,
    required this.hasMore,
  });

  const CatalogPage.empty()
    : releases = const <ExerciseReleaseSummary>[],
      total = 0,
      hasMore = false;

  final List<ExerciseReleaseSummary> releases;

  /// Rows matching the query, not rows in this page.
  final int total;
  final bool hasMore;
}

/// One published workout release that contains an exercise release (D-028,
/// SF2b DEF-08; `data-access.v1.md` 1.2.2 "Workouts containing an exercise
/// release"). Hand-written like `free_workout.dart`: the row is filtered
/// through two `!inner` embeds whose content the client does not keep.
class ExerciseWorkoutView {
  const ExerciseWorkoutView({
    required this.workoutReleaseId,
    this.title,
    this.estimatedDurationSeconds,
    this.programReleaseIds = const <String>[],
  });

  factory ExerciseWorkoutView.fromJson(Map<String, dynamic> json) {
    final translations =
        (json['translations'] as List<dynamic>?) ?? const <dynamic>[];
    final days = (json['days'] as List<dynamic>?) ?? const <dynamic>[];
    return ExerciseWorkoutView(
      workoutReleaseId: json['id'] as String,
      title: translations.isEmpty
          ? null
          : (translations.first as Map<String, dynamic>)['title'] as String?,
      estimatedDurationSeconds: (json['estimated_duration_seconds'] as num?)
          ?.toInt(),
      programReleaseIds: <String>{
        for (final day in days.cast<Map<String, dynamic>>())
          day['program_release_id'] as String,
      }.toList(growable: false),
    );
  }

  final String workoutReleaseId;

  /// Null when the locale has no translation (never for published content).
  final String? title;
  final int? estimatedDurationSeconds;

  /// The published programme releases scheduling this workout, in the order
  /// the embed returned them, without repeats; empty for a workout that is
  /// only a free workout.
  final List<String> programReleaseIds;
}
