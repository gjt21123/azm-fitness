import '../../../core/models/catalog.dart';
import '../../../core/models/free_workout.dart';

// ---------------------------------------------------------------------------
// RP4 (D-043, F20): how the Discover page groups the free-workout listing
// into the reference's sections (d067/d068). Everything is derived from the
// one listing read (data-access 1.1.0); no section needs data of its own.
// ---------------------------------------------------------------------------

/// The reference's body areas in Discover's order. A listing's area is the
/// server's `free_workout_listings.area` (data-access 1.5.0, RFC-0007 §C.4,
/// BEP1c), replacing RP4-D08's slug pattern; a listing without one, or with
/// a value this build does not know, is in no area.
enum DiscoverArea {
  abs(WorkoutArea.abs),
  chest(WorkoutArea.chest),
  arm(WorkoutArea.arm),
  leg(WorkoutArea.leg),
  shoulderBack(WorkoutArea.shoulderBack),

  /// CL1b (RFC-0009 M2): content v2's two new areas, appended so the
  /// existing tiles keep their order (PI3 combines the area pages).
  forearm(WorkoutArea.forearm),
  glute(WorkoutArea.glute);

  const DiscoverArea(this.workoutArea);

  final WorkoutArea workoutArea;

  static DiscoverArea? of(FreeWorkoutListing listing) {
    for (final area in DiscoverArea.values) {
      if (area.workoutArea == listing.area) return area;
    }
    return null;
  }

  /// The value a Discover card passes in the list's `area` query.
  static DiscoverArea? fromQuery(String? value) {
    for (final area in DiscoverArea.values) {
      if (area.name == value) return area;
    }
    return null;
  }
}

/// PI3 (1.8.0 `p091`, `p092`; RFC-0009 §B.4; CL1b-F03): Discover's four
/// combined body-focus tiles, in the reference's order. Each opens one area
/// page across its member areas: the curated `topic-area-*` section when the
/// server has it, else the listings of [areas] in this order.
enum DiscoverAreaGroup {
  chest('chest', 'topic-area-chest', <DiscoverArea>[DiscoverArea.chest]),
  armShoulder('armShoulder', 'topic-area-arm-shoulder', <DiscoverArea>[
    DiscoverArea.arm,
    DiscoverArea.forearm,
    DiscoverArea.shoulderBack,
  ]),
  gluteLeg('gluteLeg', 'topic-area-glute-leg', <DiscoverArea>[
    DiscoverArea.glute,
    DiscoverArea.leg,
  ]),
  abs('abs', 'topic-area-abs', <DiscoverArea>[DiscoverArea.abs]);

  const DiscoverAreaGroup(this.queryValue, this.topicSectionKey, this.areas);

  /// The value of the list route's `area` query. `chest` and `abs` keep
  /// the single areas' values, so an older link opens the combined page.
  final String queryValue;

  /// The curated area page (surface `topic`, CNT6's sections).
  final String topicSectionKey;

  /// The member areas, in the page's fallback order.
  final List<DiscoverArea> areas;

  /// The group that holds [area].
  static DiscoverAreaGroup of(DiscoverArea area) =>
      values.firstWhere((group) => group.areas.contains(area));

  /// The group of a curated tile item (`workout_area`), else null.
  static DiscoverAreaGroup? ofWorkoutArea(WorkoutArea? area) {
    for (final value in DiscoverArea.values) {
      if (value.workoutArea == area) return of(value);
    }
    return null;
  }

  static DiscoverAreaGroup? fromQuery(String? value) {
    for (final group in values) {
      if (group.queryValue == value) return group;
    }
    return null;
  }

  /// Whether [listing] belongs to one of the member areas.
  bool contains(FreeWorkoutListing listing) {
    final area = DiscoverArea.of(listing);
    return area != null && areas.contains(area);
  }

  /// [listings] of the member areas, area by area, each in the contract's
  /// order (the page's fallback when no curated section is read).
  List<FreeWorkoutListing> fallbackRows(List<FreeWorkoutListing> listings) =>
      <FreeWorkoutListing>[
        for (final area in areas)
          ...listings.where((row) => DiscoverArea.of(row) == area),
      ];
}

/// One "Body focus" tile: a combined area group (PI3) when the content
/// carries areas, else a focus value (the five RFC-0003 values).
class DiscoverGroup {
  const DiscoverGroup.area(DiscoverAreaGroup this.group, this.listings)
    : focus = null;

  const DiscoverGroup.focus(WorkoutFocus this.focus, this.listings)
    : group = null;

  final DiscoverAreaGroup? group;
  final WorkoutFocus? focus;

  /// The listings of the member areas (or of the focus).
  final List<FreeWorkoutListing> listings;

  /// The list route's query for this tile.
  Map<String, String> get query => group != null
      ? <String, String>{'area': group!.queryValue}
      : <String, String>{'focus': focus!.wireValue!};
}

/// The Discover page's sections, in the reference's order.
class DiscoverSections {
  const DiscoverSections({
    required this.featured,
    required this.picks,
    required this.total,
    required this.beginners,
    required this.fast,
    required this.groups,
  });

  /// [listings] in the contract's order (`focus, difficulty, sort_order`).
  factory DiscoverSections.from(List<FreeWorkoutListing> listings) {
    if (listings.isEmpty) {
      return const DiscoverSections(
        featured: null,
        picks: <FreeWorkoutListing>[],
        total: 0,
        beginners: <FreeWorkoutListing>[],
        fast: <FreeWorkoutListing>[],
        groups: <DiscoverGroup>[],
      );
    }
    final beginners = listings
        .where((row) => row.difficulty == ExerciseDifficulty.beginner)
        .toList(growable: false);
    // The banner leads with the first beginner workout (d067's banner is a
    // beginner abs plan), else the first row.
    final featured = beginners.isNotEmpty ? beginners.first : listings.first;
    // "Picks": one workout per focus in turn, so the first page mixes
    // areas rather than repeating the first focus.
    final byFocus = <WorkoutFocus, List<FreeWorkoutListing>>{};
    for (final row in listings) {
      if (row == featured) continue;
      byFocus.putIfAbsent(row.focus, () => <FreeWorkoutListing>[]).add(row);
    }
    final picks = <FreeWorkoutListing>[];
    for (var round = 0; picks.length < 4; round++) {
      var added = false;
      for (final rows in byFocus.values) {
        if (round < rows.length && picks.length < 4) {
          picks.add(rows[round]);
          added = true;
        }
      }
      if (!added) break;
    }
    final fast = listings.toList()
      ..sort(
        (a, b) =>
            a.estimatedDurationSeconds.compareTo(b.estimatedDurationSeconds),
      );
    final List<DiscoverGroup> groups;
    if (listings.any((row) => DiscoverArea.of(row) != null)) {
      // PI3: the four combined tiles, each shown while it has a workout.
      groups = <DiscoverGroup>[
        for (final group in DiscoverAreaGroup.values)
          if (group.fallbackRows(listings) case final rows when rows.isNotEmpty)
            DiscoverGroup.area(group, rows),
      ];
    } else {
      groups = <DiscoverGroup>[
        for (final focus in WorkoutFocus.selectable)
          if (listings.where((row) => row.focus == focus).toList()
              case final rows when rows.isNotEmpty)
            DiscoverGroup.focus(focus, rows),
      ];
    }
    return DiscoverSections(
      featured: featured,
      picks: picks,
      total: listings.length,
      beginners: beginners.take(8).toList(growable: false),
      fast: fast.take(4).toList(growable: false),
      groups: groups,
    );
  }

  final FreeWorkoutListing? featured;
  final List<FreeWorkoutListing> picks;
  final int total;
  final List<FreeWorkoutListing> beginners;
  final List<FreeWorkoutListing> fast;
  final List<DiscoverGroup> groups;
}
