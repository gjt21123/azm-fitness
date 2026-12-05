/// CL1b: the mock's `program_listings` rows (data-access 1.8.0/1.10.0) for
/// the two contract-fixture programmes, the opt-in level siblings and
/// personal-plan template, and an opt-in set of Home sections (RFC-0009
/// §C.3.4). Ids are mock-only. Kept apart from `contract_fixtures.dart` so
/// the shared file does not grow (the FW2b pattern).
library;

import '../models/enrollment.dart';
import 'free_workout_fixtures.dart';

/// One listing row as the release-parent read embeds it.
typedef MockListing = ({
  String programId,
  String slug,
  String familyKey,
  String level,
  String focus,
  String mapStyle,
  int sortOrder,
  String goal,
  String? personalLevel,
  String? personalFocus,
});

class ProgramListingFixtures {
  const ProgramListingFixtures._();

  static const String homeStartIntermediateReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c60';
  static const String homeStartAdvancedReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c61';
  static const String personalPlanReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c62';

  static const String homeStartProgramId =
      'a1000000-0000-4000-8000-0000000000a1';
  static const String strengthPlusProgramId =
      'a1000000-0000-4000-8000-0000000000a2';

  /// The listings of the two contract-fixture releases, by release id: Home
  /// Start is a one-level family, Strength Plus a muscle-building one.
  static const Map<String, MockListing> base = <String, MockListing>{
    '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d': (
      programId: homeStartProgramId,
      slug: 'home-start',
      familyKey: 'home-start',
      level: 'beginner',
      focus: 'full_body',
      mapStyle: 'week_grid',
      sortOrder: 1,
      goal: 'general_fitness',
      personalLevel: null,
      personalFocus: null,
    ),
    '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5e': (
      programId: strengthPlusProgramId,
      slug: 'strength-plus',
      familyKey: 'strength-plus',
      level: 'intermediate',
      focus: 'upper_body',
      mapStyle: 'week_grid',
      sortOrder: 2,
      goal: 'muscle_gain',
      personalLevel: null,
      personalFocus: null,
    ),
  };

  /// `MockBackend(programLevels: true)`: Home Start gains an intermediate and
  /// an advanced sibling (a three-level family, 1.8.0 `p141`), both free.
  static const Map<String, MockListing> siblings = <String, MockListing>{
    homeStartIntermediateReleaseId: (
      programId: 'a1000000-0000-4000-8000-0000000000a3',
      slug: 'home-start-intermediate',
      familyKey: 'home-start',
      level: 'intermediate',
      focus: 'full_body',
      mapStyle: 'week_grid',
      sortOrder: 3,
      goal: 'fat_loss',
      personalLevel: null,
      personalFocus: null,
    ),
    homeStartAdvancedReleaseId: (
      programId: 'a1000000-0000-4000-8000-0000000000a4',
      slug: 'home-start-advanced',
      familyKey: 'home-start',
      level: 'advanced',
      focus: 'full_body',
      mapStyle: 'week_grid',
      sortOrder: 4,
      goal: 'fat_loss',
      personalLevel: null,
      personalFocus: null,
    ),
  };

  /// The one personal-plan template the mock lists with
  /// `programLevels: true` (beginner, full body; RFC-0010 §G.1).
  static const MockListing personalPlan = (
    programId: 'a1000000-0000-4000-8000-0000000000a5',
    slug: 'personal-plan-beginner-full-body',
    familyKey: 'personal-plan',
    level: 'beginner',
    focus: 'full_body',
    mapStyle: 'week_grid',
    sortOrder: 27,
    goal: 'general_fitness',
    personalLevel: 'beginner',
    personalFocus: 'full_body',
  );

  /// A sibling or template release: Home Start's days under its own id,
  /// level and title.
  static ProgramReleaseView releaseFor(
    ProgramReleaseView homeStart,
    String releaseId,
    String locale,
  ) {
    final (difficulty, ar, en) = switch (releaseId) {
      homeStartIntermediateReleaseId => (
        'intermediate',
        'بداية من المنزل — متوسط',
        'Home Start — intermediate',
      ),
      homeStartAdvancedReleaseId => (
        'advanced',
        'بداية من المنزل — متقدم',
        'Home Start — advanced',
      ),
      _ => ('beginner', 'خطتك المخصصة', 'Your personal plan'),
    };
    final description = homeStart.translations.firstOrNull?.description;
    return ProgramReleaseView(
      id: releaseId,
      durationWeeks: homeStart.durationWeeks,
      sessionsPerWeek: homeStart.sessionsPerWeek,
      difficulty: difficulty,
      translations: <ProgramTranslation>[
        ProgramTranslation(
          title: locale == 'ar' ? ar : en,
          description: description,
        ),
      ],
      days: <ProgramDayView>[
        for (final day in homeStart.days)
          ProgramDayView(
            id:
                '${day.id.substring(0, day.id.length - 4)}'
                '${releaseId.substring(releaseId.length - 2)}'
                '${day.id.substring(day.id.length - 2)}',
            weekNumber: day.weekNumber,
            dayNumber: day.dayNumber,
            workoutReleaseId: day.workoutReleaseId,
            workout: day.workout,
          ),
      ],
    );
  }

  /// The row shape of the 1.10.0 catalog read for [release] and [listing].
  static Map<String, dynamic> row(
    ProgramReleaseView release,
    MockListing listing,
  ) => <String, dynamic>{
    ...release.toJson(),
    'program_id': listing.programId,
    'goal': <String, dynamic>{'code': listing.goal},
    'program': <String, dynamic>{
      'id': listing.programId,
      'slug': listing.slug,
      'listing': <String, dynamic>{
        'family_key': listing.familyKey,
        'level': listing.level,
        'focus': listing.focus,
        'map_style': listing.mapStyle,
        'sort_order': listing.sortOrder,
        'personal_level': listing.personalLevel,
        'personal_focus': listing.personalFocus,
      },
    },
  };

  /// Home sections in the 1.8.0 read shape, for `MockBackend.homeSections`:
  /// the challenge carousel naming Strength Plus before Home Start, and the
  /// body-focus tabs in the reference's order (`p065`).
  static List<Map<String, dynamic>> homeSectionRows() => <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'c5000000-0000-4000-8000-000000000001',
      'key': 'home-challenges',
      'layout': 'carousel',
      'sort_order': 1,
      'parent_section_id': null,
      'translations': <Map<String, dynamic>>[
        <String, dynamic>{
          'locale': 'ar',
          'title': 'التحديات',
          'subtitle': null,
        },
        <String, dynamic>{
          'locale': 'en',
          'title': 'Challenges',
          'subtitle': null,
        },
      ],
      'items': <Map<String, dynamic>>[
        <String, dynamic>{
          'sort_order': 1,
          'workout_id': null,
          'program_id': strengthPlusProgramId,
          'workout_area': null,
        },
        <String, dynamic>{
          'sort_order': 2,
          'workout_id': null,
          'program_id': homeStartProgramId,
          'workout_area': null,
        },
      ],
    },
    <String, dynamic>{
      'id': 'c5000000-0000-4000-8000-000000000002',
      'key': 'home-body-focus',
      'layout': 'tabs',
      'sort_order': 2,
      'parent_section_id': null,
      'translations': <Map<String, dynamic>>[
        <String, dynamic>{
          'locale': 'ar',
          'title': 'ركّز على منطقة',
          'subtitle': null,
        },
        <String, dynamic>{
          'locale': 'en',
          'title': 'Focus on an area',
          'subtitle': null,
        },
      ],
      'items': <Map<String, dynamic>>[
        for (final (index, area) in const <String>[
          'abs',
          'arm',
          'forearm',
          'chest',
          'leg',
          'glute',
          'shoulder_back',
        ].indexed)
          <String, dynamic>{
            'sort_order': index + 1,
            'workout_id': null,
            'program_id': null,
            'workout_area': area,
          },
      ],
    },
  ];

  // -------------------------------------------------------------------------
  // PI2: curated sections over the mock free workouts (data-access 1.8.0).
  // -------------------------------------------------------------------------

  /// A workout id no listing carries: the item is hidden (not listed).
  static const String unlistedWorkoutId =
      'f1000000-0000-4000-8000-0000000000ff';

  static Map<String, dynamic> _section({
    required int id,
    required String key,
    required String layout,
    required int sortOrder,
    required (String, String) title,
    (String, String)? subtitle,
    int? parent,
    List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
  }) => <String, dynamic>{
    'id': _sectionId(id),
    'key': key,
    'layout': layout,
    'sort_order': sortOrder,
    'parent_section_id': parent == null ? null : _sectionId(parent),
    'translations': <Map<String, dynamic>>[
      <String, dynamic>{
        'locale': 'ar',
        'title': title.$1,
        'subtitle': subtitle?.$1,
      },
      <String, dynamic>{
        'locale': 'en',
        'title': title.$2,
        'subtitle': subtitle?.$2,
      },
    ],
    'items': items,
  };

  static String _sectionId(int id) =>
      'c5000000-0000-4000-8000-${id.toString().padLeft(12, '0')}';

  static List<Map<String, dynamic>> _workouts(List<Object> targets) =>
      <Map<String, dynamic>>[
        for (final (index, target) in targets.indexed)
          <String, dynamic>{
            'sort_order': index + 1,
            'workout_id': target is int
                ? FreeWorkoutFixtures.workoutIdAt(target)
                : target as String,
            'program_id': null,
            'workout_area': null,
          },
      ];

  /// Home's curated sections (CNT6's keys) after [homeSectionRows]: the
  /// recommended card, "just for you" (with one unlisted item), stretch and
  /// popular goals with three tabs, the last of which has only an unlisted
  /// item and is hidden.
  static List<Map<String, dynamic>> curatedHomeSectionRows() =>
      <Map<String, dynamic>>[
        _section(
          id: 3,
          key: 'home-recommended',
          layout: 'card',
          sortOrder: 3,
          title: ('ننصحك به', 'We suggest'),
          subtitle: ('وقفة أكثر استقامة', 'A more upright stance'),
          items: _workouts(<Object>[7, 5, 0]),
        ),
        _section(
          id: 4,
          key: 'home-just-for-you',
          layout: 'rows',
          sortOrder: 4,
          title: ('اخترناها لك', 'Chosen for you'),
          items: _workouts(<Object>[3, unlistedWorkoutId, 7, 5, 1]),
        ),
        _section(
          id: 5,
          key: 'home-stretch-warm-up',
          layout: 'rows',
          sortOrder: 5,
          title: ('تمدد وإحماء', 'Stretching and warm-ups'),
          items: _workouts(<Object>[5, 0, 1]),
        ),
        _section(
          id: 6,
          key: 'home-popular-goals',
          layout: 'tabs',
          sortOrder: 6,
          title: ('أهداف يختارها كثيرون', 'Goals many people pick'),
        ),
        _section(
          id: 61,
          key: 'home-goals-muscle',
          layout: 'rows',
          sortOrder: 1,
          parent: 6,
          title: ('عضلات أقوى', 'Stronger muscles'),
          items: _workouts(<Object>[3, 4, 6, 10]),
        ),
        _section(
          id: 62,
          key: 'home-goals-fat-burn',
          layout: 'rows',
          sortOrder: 2,
          parent: 6,
          title: ('إنفاق طاقة أكثر', 'Spend more energy'),
          items: _workouts(<Object>[8, 9]),
        ),
        _section(
          id: 63,
          key: 'home-goals-keep-fit',
          layout: 'rows',
          sortOrder: 3,
          parent: 6,
          title: ('الحفاظ على اللياقة', 'Stay fit'),
          items: _workouts(<Object>[unlistedWorkoutId]),
        ),
      ];

  /// Discover's featured workout and "With equipment" list.
  static List<Map<String, dynamic>> discoverSectionRows() =>
      <Map<String, dynamic>>[
        _section(
          id: 101,
          key: 'discover-featured',
          layout: 'banner',
          sortOrder: 1,
          title: ('في الواجهة', 'In the spotlight'),
          items: _workouts(<Object>[7]),
        ),
        _section(
          id: 107,
          key: 'discover-with-equipment',
          layout: 'banner',
          sortOrder: 7,
          title: ('بالمعدات', 'With equipment'),
          items: _workouts(<Object>[4, 6, 10]),
        ),
      ];

  /// The fat-burn topic page: a programme first, then workouts (`p076`).
  static List<Map<String, dynamic>> topicSectionRows() =>
      <Map<String, dynamic>>[
        _section(
          id: 201,
          key: 'topic-fat-burn',
          layout: 'rows',
          sortOrder: 1,
          title: ('خسارة الدهون', 'Fat loss'),
          items: <Map<String, dynamic>>[
            <String, dynamic>{
              'sort_order': 1,
              'workout_id': null,
              'program_id': homeStartProgramId,
              'workout_area': null,
            },
            <String, dynamic>{
              'sort_order': 2,
              'workout_id': FreeWorkoutFixtures.workoutIdAt(8),
              'program_id': null,
              'workout_area': null,
            },
            <String, dynamic>{
              'sort_order': 3,
              'workout_id': FreeWorkoutFixtures.workoutIdAt(9),
              'program_id': null,
              'workout_area': null,
            },
          ],
        ),
      ];
}
