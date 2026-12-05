/// Free workouts outside a programme (RFC-0003, data-access 1.1.0 "Free
/// workouts"): the Discover listing and the workout label the whole-history
/// read embeds on every session.
///
/// Hand-written decoders, like `reference_option.dart`: the shapes are small
/// and the listing flattens two nested embeds into one row.
library;

import 'catalog.dart';

/// D-060 Q7: the exercise count a user reads ("6 exercises") covers the
/// main part of a workout only, so a title that names its moves ("core
/// finisher in three moves") agrees with the line beside it.
///
/// [blocks] is the `blocks:workout_blocks(block_kind,items:workout_items(
/// count))` embed: one `[{"count": n}]` per block, which PostgREST answers
/// with the block's `block_kind`. A `warmup` or `cooldown` block is left out;
/// every other kind counts, an unknown future kind included. A block read
/// without `block_kind` (a cached view written before DR9) counts, so an old
/// cache shows its old number rather than none. Null when [blocks] is null
/// (the read did not embed the count).
int? mainPartItemCount(List<dynamic>? blocks) {
  if (blocks == null) return null;
  var count = 0;
  for (final block in blocks.cast<Map<String, dynamic>>()) {
    final kind = block['block_kind'];
    if (kind == 'warmup' || kind == 'cooldown') continue;
    for (final item
        in ((block['items'] as List<dynamic>?) ?? const <dynamic>[])
            .cast<Map<String, dynamic>>()) {
      count += (item['count'] as num?)?.toInt() ?? 0;
    }
  }
  return count;
}

/// `public.workout_focus` (append-only). A value added after this build
/// shipped decodes as [unknown] (S12-D02) and is not offered as a chip.
enum WorkoutFocus {
  fullBody('full_body'),
  upperBody('upper_body'),
  lowerBody('lower_body'),
  core('core'),
  conditioning('conditioning'),
  unknown(null);

  const WorkoutFocus(this.wireValue);

  final String? wireValue;

  static WorkoutFocus fromWire(Object? value) => WorkoutFocus.values.firstWhere(
    (focus) => focus.wireValue == value,
    orElse: () => unknown,
  );

  /// The five chips, in the enum's declaration order (the server's order).
  static const List<WorkoutFocus> selectable = <WorkoutFocus>[
    fullBody,
    upperBody,
    lowerBody,
    core,
    conditioning,
  ];
}

/// `public.workout_area` (data-access 1.5.0, RFC-0007 §C.4; append-only):
/// the reference's body areas a listing is grouped by. A listing without
/// one (`area` null) is in no area tab; a value added after this build
/// shipped decodes as [unknown] and is shown in none.
enum WorkoutArea {
  abs('abs'),
  arm('arm'),
  chest('chest'),
  leg('leg'),
  shoulderBack('shoulder_back'),

  /// RFC-0009 M2 (CNT3b; CL1b): the two areas content v2 adds, appended
  /// after the RFC-0007 five so the existing order is kept.
  forearm('forearm'),
  glute('glute'),
  unknown(null);

  const WorkoutArea(this.wireValue);

  final String? wireValue;

  /// Null for a null or absent value; [unknown] for a value this build does
  /// not know.
  static WorkoutArea? fromWire(Object? value) {
    if (value == null) return null;
    return WorkoutArea.values.firstWhere(
      (area) => area.wireValue == value,
      orElse: () => unknown,
    );
  }
}

/// `public.workout_topic` (data-access 1.8.0, RFC-0009 §C.3.2;
/// append-only): what a listing is for. "With equipment" and "quick" are
/// derived, never stored. A value this build does not know is dropped.
enum WorkoutTopic {
  fatBurn('fat_burn'),
  muscleBuilding('muscle_building'),
  keepFit('keep_fit'),
  hiit('hiit'),
  warmUp('warm_up'),
  stretch('stretch'),
  mobility('mobility');

  const WorkoutTopic(this.wireValue);

  final String wireValue;

  static WorkoutTopic? fromWire(Object? value) => WorkoutTopic.values
      .where((topic) => topic.wireValue == value)
      .firstOrNull;
}

/// RFC-0009 §C.3.2: "quick" is `estimated_duration_seconds <= 600`.
const int quickWorkoutMaxSeconds = 600;

ExerciseDifficulty _difficultyFromWire(Object? value) =>
    ExerciseDifficulty.values.firstWhere(
      (level) => level.wireValue == value,
      orElse: () => ExerciseDifficulty.unknown,
    );

/// One `free_workout_listings` row as the Discover query returns it, with its
/// single published release flattened in.
class FreeWorkoutListing {
  const FreeWorkoutListing({
    required this.workoutId,
    required this.focus,
    required this.difficulty,
    required this.sortOrder,
    required this.slug,
    required this.workoutReleaseId,
    required this.estimatedDurationSeconds,
    required this.title,
    this.entitlementKey,
    this.area,
    this.exerciseCount,
    this.topics = const <WorkoutTopic>{},
  });

  /// Decodes one row. Returns null when the workout has no published release
  /// in the embed (nothing to preview or start), which the contract's
  /// `workout.releases.status=eq.published` filter makes possible.
  static FreeWorkoutListing? fromJson(Map<String, dynamic> json) {
    final workout = json['workout'] as Map<String, dynamic>?;
    final releases = (workout?['releases'] as List<dynamic>?) ?? const [];
    if (workout == null || releases.isEmpty) return null;
    final release = releases.first as Map<String, dynamic>;
    final translations =
        (release['translations'] as List<dynamic>?) ?? const <dynamic>[];
    final entitlement = json['entitlement'] as Map<String, dynamic>?;
    // data-access 1.5.0 (RFC-0007 §D.4): the release's
    // `blocks:workout_blocks(block_kind,items:workout_items(count))` embed;
    // absent when the read does not embed it. D-060 Q7: the count covers
    // the main part only ([mainPartItemCount]).
    final exerciseCount = mainPartItemCount(
      release['blocks'] as List<dynamic>?,
    );
    return FreeWorkoutListing(
      workoutId: json['workout_id'] as String,
      focus: WorkoutFocus.fromWire(json['focus']),
      difficulty: _difficultyFromWire(json['difficulty']),
      sortOrder: (json['sort_order'] as num).toInt(),
      slug: workout['slug'] as String,
      workoutReleaseId: release['id'] as String,
      estimatedDurationSeconds: (release['estimated_duration_seconds'] as num)
          .toInt(),
      // The read filters translations by locale, so there is at most one;
      // the slug keeps a row readable if a translation is missing.
      title: translations.isEmpty
          ? workout['slug'] as String
          : (translations.first as Map<String, dynamic>)['title'] as String,
      entitlementKey: entitlement?['key'] as String?,
      area: WorkoutArea.fromWire(json['area']),
      exerciseCount: exerciseCount,
      // data-access 1.8.0 (PI2): `topics:free_workout_listing_topics(topic)`;
      // empty when the read does not embed it.
      topics: <WorkoutTopic>{
        for (final row in (json['topics'] as List<dynamic>?) ?? const [])
          ?WorkoutTopic.fromWire((row as Map<String, dynamic>)['topic']),
      },
    );
  }

  final String workoutId;
  final WorkoutFocus focus;
  final ExerciseDifficulty difficulty;
  final int sortOrder;
  final String slug;

  /// The release the preview opens and the start sends (`start_free_workout`
  /// takes the release id, not the workout id).
  final String workoutReleaseId;
  final int estimatedDurationSeconds;
  final String title;

  /// Null for a free row; the entitlement key (`premium`) for a locked one.
  final String? entitlementKey;

  bool get isPremium => entitlementKey != null;

  /// The body area (data-access 1.5.0), null when the listing has none.
  final WorkoutArea? area;

  /// How many items the main part of the published release lists (the
  /// reference's "N exercises"; D-060 Q7: warm-up and cool-down left out),
  /// null when the read did not embed the count.
  final int? exerciseCount;

  /// The listing's stored topics (data-access 1.8.0); empty when none.
  final Set<WorkoutTopic> topics;

  /// RFC-0009 §C.3.2 (CNT5d-F07): a quick workout lasts at most 600 s.
  bool get isQuick =>
      estimatedDurationSeconds > 0 &&
      estimatedDurationSeconds <= quickWorkoutMaxSeconds;

  /// Whole minutes, rounded up like every workout's minute label (LG1).
  int get minutes => workoutMinutesFor(estimatedDurationSeconds);
}

/// LG1 (REA4 C2): the one "N min" label of programme days, free workouts and
/// previews: the seconds over 60 rounded up, as the reference's `dla.p`
/// does, and 0 for no time. Replaces RFC-0003 §3.2's rounded-down free
/// listing and the programme day's rounded value, so the same workout reads
/// the same everywhere.
int workoutMinutesFor(int seconds) => seconds <= 0 ? 0 : (seconds / 60).ceil();

/// The `workout_release` embed of the whole-history read: the session's own
/// release with its titles. The read asks for every locale (at most two
/// rows) so the screen picks the active one without a locale argument.
class SessionWorkoutRelease {
  const SessionWorkoutRelease({
    required this.id,
    required this.titles,
    this.workoutId,
  });

  factory SessionWorkoutRelease.fromJson(Map<String, dynamic> json) {
    final translations =
        (json['translations'] as List<dynamic>?) ?? const <dynamic>[];
    return SessionWorkoutRelease(
      id: json['id'] as String,
      workoutId: json['workout_id'] as String?,
      titles: <String, String>{
        for (final row in translations.cast<Map<String, dynamic>>())
          if (row['locale'] is String && row['title'] is String)
            row['locale'] as String: row['title'] as String,
      },
    );
  }

  final String id;

  /// The release's workout (data-access 1.5.0, RFC-0007 §D.3): matches a
  /// listing, which is keyed by workout, for "Last time". Null for a read
  /// that does not select it.
  final String? workoutId;

  /// `locale` -> title.
  final Map<String, String> titles;

  /// The title in [locale], else any title, else null.
  String? titleFor(String locale) =>
      titles[locale] ?? (titles.isEmpty ? null : titles.values.first);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    if (workoutId != null) 'workout_id': workoutId,
    'translations': <Map<String, String>>[
      for (final entry in titles.entries)
        <String, String>{'locale': entry.key, 'title': entry.value},
    ],
  };
}
