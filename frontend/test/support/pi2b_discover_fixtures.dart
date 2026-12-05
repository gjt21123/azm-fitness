import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';

// PI2b: a cut-down copy of CNT6's v2 Discover content (`content-sections.v1.json`)
// for the Discover, area-page and search widget tests: listings with topics
// and areas, the nine Discover sections and one area topic page. The titles
// are placeholders; the featured subtitle stays null like the authored
// content. Optional descriptions use an explicit synthetic widget case.
// DR9's goldens read published content (`content_backed.dart`).

FreeWorkoutListing pi2bRow(
  String slug, {
  int seconds = 900,
  WorkoutArea? area,
  Set<WorkoutTopic> topics = const <WorkoutTopic>{},
  ExerciseDifficulty level = ExerciseDifficulty.beginner,
}) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: WorkoutFocus.core,
  difficulty: level,
  sortOrder: 1,
  slug: slug,
  area: area,
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: seconds,
  title: 'T $slug',
  topics: topics,
);

/// The v2 shape of CNT6's Discover content, cut down.
final List<FreeWorkoutListing> pi2bRows = <FreeWorkoutListing>[
  pi2bRow(
    'core-finisher-3',
    seconds: 540,
    topics: <WorkoutTopic>{WorkoutTopic.fatBurn},
  ),
  pi2bRow('core-burn-beginner', topics: <WorkoutTopic>{WorkoutTopic.fatBurn}),
  pi2bRow('move-more'),
  pi2bRow('abs-four-moves'),
  pi2bRow(
    'tabata-quick',
    seconds: 360,
    topics: <WorkoutTopic>{WorkoutTopic.hiit, WorkoutTopic.fatBurn},
  ),
  pi2bRow('plank-ladder', seconds: 1200),
  pi2bRow('dumbbell-core', topics: <WorkoutTopic>{WorkoutTopic.muscleBuilding}),
  pi2bRow('full-body-stretch', topics: <WorkoutTopic>{WorkoutTopic.stretch}),
  pi2bRow(
    'morning-mobility',
    seconds: 480,
    topics: <WorkoutTopic>{WorkoutTopic.warmUp},
  ),
  pi2bRow('bedtime-stretch', topics: <WorkoutTopic>{WorkoutTopic.stretch}),
  pi2bRow('neck-shoulder-release', seconds: 420),
  pi2bRow('shoulder-tension-release', seconds: 480),
  pi2bRow(
    'knee-friendly-mobility',
    topics: <WorkoutTopic>{WorkoutTopic.mobility},
  ),
  pi2bRow('arms-no-push-ups'),
  pi2bRow('arm-beginner', area: WorkoutArea.arm),
  pi2bRow('forearm-beginner', area: WorkoutArea.forearm),
  pi2bRow('shoulder-back-beginner', area: WorkoutArea.shoulderBack),
  pi2bRow('glute-beginner', area: WorkoutArea.glute),
  pi2bRow('leg-beginner', area: WorkoutArea.leg),
  pi2bRow('chest-beginner', area: WorkoutArea.chest),
  pi2bRow('abs-beginner', area: WorkoutArea.abs),
];

Map<String, dynamic> _section(
  int id,
  String key,
  String layout, {
  required (String, String) title,
  (String, String)? subtitle,
  List<String> workouts = const <String>[],
  List<String> areas = const <String>[],
  List<String> programs = const <String>[],
}) => <String, dynamic>{
  'id': 'c6000000-0000-4000-8000-${id.toString().padLeft(12, '0')}',
  'key': key,
  'layout': layout,
  'sort_order': id,
  'parent_section_id': null,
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
  'items': <Map<String, dynamic>>[
    for (final (i, slug) in workouts.indexed)
      <String, dynamic>{
        'sort_order': i + 1,
        'workout_id': 'w-$slug',
        'program_id': null,
        'workout_area': null,
      },
    for (final (i, program) in programs.indexed)
      <String, dynamic>{
        'sort_order': workouts.length + i + 1,
        'workout_id': null,
        'program_id': program,
        'workout_area': null,
      },
    for (final (i, area) in areas.indexed)
      <String, dynamic>{
        'sort_order': i + 1,
        'workout_id': null,
        'program_id': null,
        'workout_area': area,
      },
  ],
};

List<Map<String, dynamic>> pi2bDiscoverSections() => <Map<String, dynamic>>[
  _section(
    1,
    'discover-featured',
    'banner',
    title: ('في الواجهة', 'In the spotlight'),
    workouts: <String>['core-finisher-3'],
  ),
  _section(
    2,
    'discover-picked',
    'rows',
    title: ('اختياراتنا', 'Our picks'),
    workouts: <String>['core-burn-beginner', 'move-more'],
  ),
  _section(
    3,
    'discover-stay-active',
    'card',
    title: ('نشاط كل يوم', 'Active every day'),
    workouts: <String>['move-more', 'morning-mobility'],
  ),
  _section(
    4,
    'discover-beginners',
    'carousel',
    title: ('للبداية', 'To get started'),
    workouts: <String>['abs-four-moves'],
  ),
  _section(
    5,
    'discover-quick',
    'rows',
    title: ('وقتك قصير', 'Short on time'),
    workouts: <String>['tabata-quick', 'core-finisher-3'],
  ),
  _section(
    6,
    'discover-challenge',
    'carousel',
    title: ('اختبر نفسك', 'Test yourself'),
    workouts: <String>['plank-ladder'],
    programs: <String>[ProgramListingFixtures.homeStartProgramId],
  ),
  _section(
    7,
    'discover-with-equipment',
    'banner',
    title: ('بالمعدات', 'With equipment'),
    subtitle: ('دمبل وحبل مطاطي', 'Dumbbells and bands'),
    workouts: <String>['dumbbell-core', 'gone'],
  ),
  _section(
    8,
    'discover-stretch',
    'grid',
    title: ('تمدد', 'Stretching'),
    workouts: <String>[
      'full-body-stretch',
      'morning-mobility',
      'bedtime-stretch',
      'neck-shoulder-release',
      'shoulder-tension-release',
      'knee-friendly-mobility',
    ],
  ),
  _section(
    9,
    'discover-body-focus',
    'tiles',
    title: ('حسب المنطقة', 'By body area'),
    areas: <String>['chest', 'arm', 'glute', 'abs'],
  ),
];

List<Map<String, dynamic>> pi2bTopicSections() => <Map<String, dynamic>>[
  _section(
    21,
    'topic-area-arm-shoulder',
    'rows',
    title: ('الذراعان والكتفان', 'Arms and shoulders'),
    workouts: <String>['arms-no-push-ups', 'forearm-beginner', 'arm-beginner'],
  ),
];
