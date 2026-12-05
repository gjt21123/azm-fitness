/// Programme families, the level selector and the challenge-list tabs
/// (RFC-0009 §B.3, §C.3.3 M5; data-access 1.8.0 "Programme families" with
/// 1.10.0's personal-plan markers).
///
/// Hand-written decoders, like `free_workout.dart`: the catalog read keeps
/// `program_releases` as the parent (so the days embed is unchanged) and adds
/// the listing through `program:programs!inner(listing:program_listings!inner(…))`,
/// which these classes flatten into one row.
library;

import 'catalog.dart';
import 'enrollment.dart';
import 'free_workout.dart';

/// `program_listings.map_style`: how the programme's map is drawn.
enum ProgramMapStyle {
  weekGrid('week_grid'),
  dayList('day_list'),
  unknown(null);

  const ProgramMapStyle(this.wireValue);

  final String? wireValue;

  static ProgramMapStyle fromWire(Object? value) => ProgramMapStyle.values
      .firstWhere((style) => style.wireValue == value, orElse: () => unknown);
}

/// `fitness_level` decoded with the catalog's "unknown is data" rule.
ExerciseDifficulty programLevelFromWire(Object? value) => switch (value) {
  'beginner' => ExerciseDifficulty.beginner,
  'intermediate' => ExerciseDifficulty.intermediate,
  'advanced' => ExerciseDifficulty.advanced,
  _ => ExerciseDifficulty.unknown,
};

/// One listed programme of the challenge catalog: its published release
/// (with the days the plan page draws) and its `program_listings` row.
class ProgramListing {
  const ProgramListing({
    required this.release,
    required this.programId,
    required this.familyKey,
    required this.level,
    required this.focus,
    required this.mapStyle,
    required this.sortOrder,
    this.slug,
    this.goalCode,
    this.personalLevel,
    this.personalFocus,
    this.tabMembership = const ProgramTabMembership.legacy(),
  });

  /// Decodes one `program_releases` row of the 1.10.0 catalog read. The
  /// listing embed is a one-to-one (`program_listings.program_id` is the
  /// primary key), so PostgREST answers an object; a one-element list is
  /// accepted too. Returns null for a row without a listing, which the
  /// `!inner` embed never sends.
  static ProgramListing? fromReleaseRow(
    Map<String, dynamic> json, {
    bool requireMembership = false,
  }) {
    final program = _one(json['program']);
    final listing = program == null ? null : _one(program['listing']);
    if (listing == null) {
      if (requireMembership) {
        throw const FormatException('Missing programme listing embed');
      }
      return null;
    }
    final goal = _one(json['goal']);
    return ProgramListing(
      release: ProgramReleaseView.fromJson(json),
      programId:
          (json['program_id'] as String?) ?? (program!['id'] as String?) ?? '',
      slug: program!['slug'] as String?,
      familyKey: listing['family_key']! as String,
      level: programLevelFromWire(listing['level']),
      focus: WorkoutFocus.fromWire(listing['focus']),
      mapStyle: ProgramMapStyle.fromWire(listing['map_style']),
      sortOrder: (listing['sort_order'] as num?)?.toInt() ?? 0,
      goalCode: goal?['code'] as String?,
      personalLevel: listing['personal_level'] as String?,
      personalFocus: listing['personal_focus'] as String?,
      tabMembership: ProgramTabMembership.fromJson(
        listing,
        required: requireMembership,
      ),
    );
  }

  static Map<String, dynamic>? _one(Object? value) => switch (value) {
    final Map<String, dynamic> map => map,
    final Map<dynamic, dynamic> map => map.cast<String, dynamic>(),
    [final Map<dynamic, dynamic> first, ...] => first.cast<String, dynamic>(),
    _ => null,
  };

  final ProgramReleaseView release;

  /// `programs.id`: what a section item and the family read name.
  final String programId;
  final String? slug;
  final String familyKey;

  /// `program_listings.level`, equal to the release's difficulty.
  final ExerciseDifficulty level;
  final WorkoutFocus focus;
  final ProgramMapStyle mapStyle;
  final int sortOrder;

  /// The release's `goals.code` (`muscle_gain`, `fat_loss`, …), the goal tabs.
  final String? goalCode;

  /// Set only on a personal-plan template (data-access 1.10.0); the catalog
  /// read filters them out (`personal_level=is.null`).
  final String? personalLevel;
  final String? personalFocus;
  final ProgramTabMembership tabMembership;

  bool get isPersonalPlan => personalLevel != null && personalFocus != null;
}

/// The challenge list's tabs (1.8.0 `p016`; RFC-0009 §B.3): All, muscle
/// building and weight loss from the release's goal code, full body from the
/// listing's focus.
enum ProgramTab {
  all,
  muscleBuilding,
  weightLoss,
  fullBody;

  /// The goal codes of `public.goals` the two goal tabs read.
  static const String muscleGainGoal = 'muscle_gain';
  static const String fatLossGoal = 'fat_loss';

  String? get wireValue => switch (this) {
    all => null,
    muscleBuilding => 'muscle_building',
    weightLoss => 'weight_loss',
    fullBody => 'full_body',
  };

  bool matches(ProgramListing listing) {
    if (this == all) return true;
    final decision = listing.tabMembership.decisions[wireValue];
    if (decision != null) return decision;
    return switch (this) {
      all => true,
      muscleBuilding => listing.goalCode == muscleGainGoal,
      weightLoss => listing.goalCode == fatLossGoal,
      fullBody => listing.focus == WorkoutFocus.fullBody,
    };
  }
}

/// The programmes that share a `family_key`, one per level (RFC-0009
/// §C.3.3), easiest first.
class ProgramFamily {
  ProgramFamily(this.key, Iterable<ProgramListing> members)
    : members = List<ProgramListing>.unmodifiable(
        members.toList()..sort(_byLevelThenOrder),
      );

  final String key;
  final List<ProgramListing> members;

  /// The family's place in the list: its first member's `sort_order`.
  int get sortOrder =>
      members.map((member) => member.sortOrder).reduce((a, b) => a < b ? a : b);

  /// A family with one level shows no selector.
  bool get hasLevels => members.length > 1;

  List<ExerciseDifficulty> get levels => <ExerciseDifficulty>[
    for (final member in members) member.level,
  ];

  ProgramListing? atLevel(ExerciseDifficulty level) {
    for (final member in members) {
      if (member.level == level) return member;
    }
    return null;
  }

  /// The member a card shows: the one at [level] when the family has it,
  /// else the easiest.
  ProgramListing representative(ExerciseDifficulty? level) =>
      (level == null ? null : atLevel(level)) ?? members.first;

  /// True when [tab] matches any member, so a family whose levels carry
  /// different goals still shows under each.
  bool matches(ProgramTab tab) => members.any(tab.matches);

  bool contains(String releaseId) =>
      members.any((member) => member.release.id == releaseId);

  static int _byLevelThenOrder(ProgramListing a, ProgramListing b) {
    final byLevel = _levelRank(a.level).compareTo(_levelRank(b.level));
    return byLevel != 0 ? byLevel : a.sortOrder.compareTo(b.sortOrder);
  }

  static int _levelRank(ExerciseDifficulty level) => switch (level) {
    ExerciseDifficulty.beginner => 0,
    ExerciseDifficulty.intermediate => 1,
    ExerciseDifficulty.advanced => 2,
    ExerciseDifficulty.unknown => 3,
  };

  /// Groups [listings] into families in list order (the smallest
  /// `sort_order` of each family first, then the family key).
  static List<ProgramFamily> group(Iterable<ProgramListing> listings) {
    final byKey = <String, List<ProgramListing>>{};
    for (final listing in listings) {
      byKey
          .putIfAbsent(listing.familyKey, () => <ProgramListing>[])
          .add(listing);
    }
    final families = <ProgramFamily>[
      for (final MapEntry(:key, :value) in byKey.entries)
        ProgramFamily(key, value),
    ];
    families.sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.key.compareTo(b.key);
    });
    return families;
  }
}

/// Validated v1 decisions. Old successful payloads may omit both fields;
/// modern reads must carry the complete left embed, including an empty list.
class ProgramTabMembership {
  const ProgramTabMembership.legacy() : decisions = const {};
  ProgramTabMembership._(Map<String, bool> values)
    : decisions = Map.unmodifiable(values);

  final Map<String, bool> decisions;

  factory ProgramTabMembership.fromJson(
    Map<String, dynamic> json, {
    bool required = false,
  }) {
    final hasMarker = json.containsKey('tab_membership_version');
    final hasRows = json.containsKey('tab_memberships');
    if (json['tab_membership_version'] == null && !hasRows && !required) {
      return const ProgramTabMembership.legacy();
    }
    if (!hasMarker || !hasRows) {
      throw const FormatException('Missing tab membership projection');
    }
    final version = json['tab_membership_version'];
    final rows = json['tab_memberships'];
    if (version != null && version != 1) {
      throw const FormatException('Unsupported tab membership version');
    }
    if (rows is! List) {
      throw const FormatException('Unreadable tab membership embed');
    }
    if (version == null && rows.isNotEmpty) {
      throw const FormatException('Unmarked tab decisions');
    }
    final decisions = <String, bool>{};
    for (final row in rows) {
      if (row is! Map) throw const FormatException('Invalid tab decision');
      final tab = row['tab'];
      final decision = row['decision'];
      if (!const [
            'muscle_building',
            'weight_loss',
            'full_body',
          ].contains(tab) ||
          !const ['include', 'exclude'].contains(decision) ||
          decisions.containsKey(tab)) {
        throw const FormatException('Invalid or duplicate tab decision');
      }
      decisions[tab as String] = decision == 'include';
    }
    return ProgramTabMembership._(decisions);
  }
}
