import '../../../core/models/catalog.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/free_workout.dart';
import '../../catalog/application/discover_sections.dart';

// ---------------------------------------------------------------------------
// RP2b (D-048, 1.8.0 `p012`–`p015`): what the search page filters and
// matches. Everything comes from the lists the app already reads (the
// free-workout listing with its topics, the published programmes and, for
// PI2b's derived "With equipment" type, Discover's curated sections).
// ---------------------------------------------------------------------------

/// The duration tiles of `p012`, in whole minutes (RFC-0003 §3.2). PI2b
/// (RFC-0009 §C.3.2): the first tile is "quick", `isQuick` (≤ 600 s).
enum SearchDuration {
  short(0, 10),
  medium(11, 20),
  long(21, 30);

  const SearchDuration(this.minMinutes, this.maxMinutes);

  final int minMinutes;
  final int maxMinutes;

  bool matches(FreeWorkoutListing listing) => this == short
      ? listing.isQuick
      : listing.minutes >= minMinutes && listing.minutes <= maxMinutes;
}

/// PI2b (`p012` "Workout type"; RFC-0009 §C.3.2): a stored topic, or the
/// derived "With equipment" ([topic] null): the workouts of Discover's
/// curated `discover-with-equipment` collection ([equipmentWorkoutIds]),
/// because the listing read carries no item equipment (PI2-D02).
class SearchType {
  const SearchType.topic(WorkoutTopic this.topic)
    : equipmentWorkoutIds = const <String>{};

  const SearchType.withEquipment(this.equipmentWorkoutIds) : topic = null;

  final WorkoutTopic? topic;
  final Set<String> equipmentWorkoutIds;

  bool get isEquipment => topic == null;

  /// A stable name for keys: the topic's, or `withEquipment`.
  String get name => topic?.name ?? 'withEquipment';

  bool matches(FreeWorkoutListing listing) => topic != null
      ? listing.topics.contains(topic)
      : equipmentWorkoutIds.contains(listing.workoutId);

  /// The reference's tiles in its column order (two rows, filled column by
  /// column: fat burn, warm-up; build muscle, with equipment; HIIT,
  /// stretching), then AZM's other two topics.
  static List<SearchType> ordered(Set<String> equipmentWorkoutIds) =>
      <SearchType>[
        const SearchType.topic(WorkoutTopic.fatBurn),
        const SearchType.topic(WorkoutTopic.warmUp),
        const SearchType.topic(WorkoutTopic.muscleBuilding),
        SearchType.withEquipment(equipmentWorkoutIds),
        const SearchType.topic(WorkoutTopic.hiit),
        const SearchType.topic(WorkoutTopic.stretch),
        const SearchType.topic(WorkoutTopic.keepFit),
        const SearchType.topic(WorkoutTopic.mobility),
      ];
}

/// DR4 (PI2b-F04, `p012`, dump `ui/p012-search-browse.xml`): the body-focus
/// wells in the reference's order: Full body first, then the areas, with
/// arm and forearm, and glutes and legs, combined as the reference's
/// «الذراع» and «ردف والساقين» are. Full body matches the listing's
/// `full_body` focus; every other well matches its member areas.
enum SearchWell {
  fullBody(<DiscoverArea>[]),
  abs(<DiscoverArea>[DiscoverArea.abs]),
  arm(<DiscoverArea>[DiscoverArea.arm, DiscoverArea.forearm]),
  gluteLeg(<DiscoverArea>[DiscoverArea.glute, DiscoverArea.leg]),
  chest(<DiscoverArea>[DiscoverArea.chest]),
  shoulderBack(<DiscoverArea>[DiscoverArea.shoulderBack]);

  const SearchWell(this.areas);

  /// The member areas; empty for [fullBody].
  final List<DiscoverArea> areas;

  bool matches(FreeWorkoutListing listing) => this == fullBody
      ? listing.focus == WorkoutFocus.fullBody
      : areas.contains(DiscoverArea.of(listing));
}

/// One browse tile: exactly one of the filters of `p012`.
class SearchFilter {
  const SearchFilter.area(DiscoverArea this.area)
    : well = null,
      focus = null,
      type = null,
      level = null,
      duration = null;

  /// DR4: a body-focus well (Full body or combined areas).
  const SearchFilter.well(SearchWell this.well)
    : area = null,
      focus = null,
      type = null,
      level = null,
      duration = null;

  const SearchFilter.focus(WorkoutFocus this.focus)
    : area = null,
      well = null,
      type = null,
      level = null,
      duration = null;

  /// PI2b: a workout type (a topic or "With equipment").
  const SearchFilter.type(SearchType this.type)
    : area = null,
      well = null,
      focus = null,
      level = null,
      duration = null;

  const SearchFilter.level(ExerciseDifficulty this.level)
    : area = null,
      well = null,
      focus = null,
      type = null,
      duration = null;

  const SearchFilter.duration(SearchDuration this.duration)
    : area = null,
      well = null,
      focus = null,
      type = null,
      level = null;

  final DiscoverArea? area;
  final SearchWell? well;
  final WorkoutFocus? focus;
  final SearchType? type;
  final ExerciseDifficulty? level;
  final SearchDuration? duration;

  bool matches(FreeWorkoutListing listing) {
    if (area != null) return DiscoverArea.of(listing) == area;
    if (well != null) return well!.matches(listing);
    if (focus != null) return listing.focus == focus;
    if (type != null) return type!.matches(listing);
    if (level != null) return listing.difficulty == level;
    return duration!.matches(listing);
  }

  /// [listings] that pass, in the contract's order.
  List<FreeWorkoutListing> apply(List<FreeWorkoutListing> listings) =>
      listings.where(matches).toList(growable: false);
}

/// The browse page's tiles: only those with at least one workout behind
/// them (an empty tile would open an empty list).
///
/// PI2b: "Workout type" shows the [types] (the topics and the derived
/// "With equipment") when any listing carries a type; otherwise it keeps
/// RP2b's focus values ([focuses]), so content without topics still has
/// the section.
class SearchBrowse {
  const SearchBrowse({
    required this.areas,
    required this.focuses,
    required this.levels,
    required this.durations,
    this.types = const <SearchType>[],
    this.wells = const <SearchWell>[],
  });

  factory SearchBrowse.from(
    List<FreeWorkoutListing> listings, {
    Set<String> equipmentWorkoutIds = const <String>{},
  }) {
    bool any(SearchFilter filter) => listings.any(filter.matches);
    final types = <SearchType>[
      for (final type in SearchType.ordered(equipmentWorkoutIds))
        if (any(SearchFilter.type(type))) type,
    ];
    return SearchBrowse(
      areas: <DiscoverArea>[
        for (final area in DiscoverArea.values)
          if (any(SearchFilter.area(area))) area,
      ],
      wells: <SearchWell>[
        for (final well in SearchWell.values)
          if (any(SearchFilter.well(well))) well,
      ],
      types: types,
      focuses: types.isNotEmpty
          ? const <WorkoutFocus>[]
          : <WorkoutFocus>[
              for (final focus in WorkoutFocus.values)
                if (focus != WorkoutFocus.unknown &&
                    any(SearchFilter.focus(focus)))
                  focus,
            ],
      levels: <ExerciseDifficulty>[
        for (final level in const <ExerciseDifficulty>[
          ExerciseDifficulty.beginner,
          ExerciseDifficulty.intermediate,
          ExerciseDifficulty.advanced,
        ])
          if (any(SearchFilter.level(level))) level,
      ],
      durations: <SearchDuration>[
        for (final duration in SearchDuration.values)
          if (any(SearchFilter.duration(duration))) duration,
      ],
    );
  }

  final List<DiscoverArea> areas;

  /// DR4: the body-focus wells shown (Full body and combined areas).
  final List<SearchWell> wells;

  /// PI2b's workout types; empty when no listing carries one.
  final List<SearchType> types;

  /// RP2b's focus types, used only while [types] is empty.
  final List<WorkoutFocus> focuses;
  final List<ExerciseDifficulty> levels;
  final List<SearchDuration> durations;
}

/// Folds case and the Arabic forms a user types interchangeably: the
/// diacritics and tatweel go, the alef forms become a bare alef, `ة` `ه`
/// and `ى` `ي`.
String normalizeSearchText(String value) {
  final buffer = StringBuffer();
  for (final rune in value.toLowerCase().trim().runes) {
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 ||
        rune == 0x0640) {
      continue;
    }
    buffer.writeCharCode(switch (rune) {
      0x0622 || 0x0623 || 0x0625 || 0x0671 => 0x0627,
      0x0629 => 0x0647,
      0x0649 => 0x064A,
      _ => rune,
    });
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// What a typed query finds (`p015`).
class SearchMatches {
  const SearchMatches({required this.programs, required this.workouts});

  factory SearchMatches.of(
    String query, {
    required List<ProgramReleaseView> programs,
    required List<FreeWorkoutListing> workouts,
  }) {
    final needle = normalizeSearchText(query);
    if (needle.isEmpty) {
      return const SearchMatches(
        programs: <ProgramReleaseView>[],
        workouts: <FreeWorkoutListing>[],
      );
    }
    bool hit(String? text) =>
        text != null && normalizeSearchText(text).contains(needle);
    return SearchMatches(
      programs: <ProgramReleaseView>[
        for (final program in programs)
          if (program.translations.any(
            (row) => hit(row.title) || hit(row.description),
          ))
            program,
      ],
      workouts: <FreeWorkoutListing>[
        for (final workout in workouts)
          if (hit(workout.title)) workout,
      ],
    );
  }

  final List<ProgramReleaseView> programs;
  final List<FreeWorkoutListing> workouts;

  bool get isEmpty => programs.isEmpty && workouts.isEmpty;
}
