import 'dart:convert' show json;
import 'dart:io' show Directory, File;

import 'package:azm_app/core/backend/program_listing_row.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/content_section.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/program_listing.dart';

/// DR9 (PAR2 X10): golden fixtures read from the content AZM publishes,
/// `backend/content/*.json` (CNT5/CNT6), instead of hand-made rows.
///
/// Every title, duration, count, topic, section and programme fact comes
/// from the same files the import loads, decoded through the app's own wire
/// decoders (`FreeWorkoutListing.fromJson`, `ProgramListing.fromReleaseRow`,
/// `ContentSection.fromJson`), so a golden shows what a user would read:
/// the real Arabic titles, the real exercise counts (D-060 Q7, main part
/// only), no invented subtitles, and programmes whose weeks, sessions and
/// days agree. Read once per test file from the repository checkout (tests
/// run in `frontend/`); nothing is copied into the test tree, so a content
/// release changes the goldens with it. The programme shards are merged
/// with their re-releases as the seeds are (CB1, DR12I-F01).
class AzmContent {
  AzmContent._(
    this._workouts,
    this._programs,
    this._freeListings,
    this._programListings,
    this._sections,
  );

  /// Loads the content files. Synchronous, so it can run in `main` or
  /// `setUpAll`, outside a test's fake async zone.
  factory AzmContent.load({String root = '../backend/content'}) {
    Map<String, dynamic> read(String path) =>
        json.decode(File('$root/$path').readAsStringSync())
            as Map<String, dynamic>;

    // CB1 (DR12I-F01): the frozen base, then every programme shard in
    // file-name order, as `backend/scripts/programs.mjs` (`assemble`) merges
    // them for the seeds: a shard with `"staged": true` is left out; every
    // other shard's new `workouts` and `programs` are added first, then its
    // `rereleases` and `program_rereleases` replace the entry with the same
    // slug and id, in file order. A re-release must carry a new release_id.
    final shards =
        (Directory('$root/programs')
                .listSync()
                .whereType<File>()
                .map((f) => f.uri.pathSegments.last)
                .where((name) => name.endsWith('.v2.json'))
                .toList()
              ..sort())
            .map((name) => (name, read('programs/$name')))
            .where((shard) => shard.$2['staged'] != true)
            .toList();
    final workouts = <String, Map<String, dynamic>>{};
    final programs = <String, Map<String, dynamic>>{};
    List<Map<String, dynamic>> entries(Map<String, dynamic> file, String key) =>
        ((file[key] as List<dynamic>?) ?? const <dynamic>[])
            .cast<Map<String, dynamic>>();
    for (final file in <Map<String, dynamic>>[
      read('program-catalog.v1.json'),
      for (final (_, doc) in shards) doc,
    ]) {
      for (final workout in entries(file, 'workouts')) {
        workouts[workout['slug'] as String] = workout;
      }
      for (final program in entries(file, 'programs')) {
        programs[program['slug'] as String] = program;
      }
    }
    void rerelease(
      Map<String, Map<String, dynamic>> into,
      Map<String, dynamic> entry,
      String idKey,
      String shard,
    ) {
      final slug = entry['slug'] as String;
      final current = into[slug];
      if (current == null || current[idKey] != entry[idKey]) {
        throw StateError(
          '$shard: re-release $slug: no entry with that '
          'slug and $idKey',
        );
      }
      if (current['release_id'] == entry['release_id']) {
        throw StateError(
          '$shard: re-release $slug keeps release_id '
          '${entry['release_id']}',
        );
      }
      into[slug] = entry;
    }

    for (final (name, doc) in shards) {
      for (final entry in entries(doc, 'rereleases')) {
        rerelease(workouts, entry, 'workout_id', name);
      }
      for (final entry in entries(doc, 'program_rereleases')) {
        rerelease(programs, entry, 'program_id', name);
      }
    }
    List<Map<String, dynamic>> list(Map<String, dynamic> file, String key) =>
        (file[key] as List<dynamic>).cast<Map<String, dynamic>>();
    return AzmContent._(
      workouts,
      programs,
      list(read('free-workouts.v1.json'), 'listings'),
      list(read('program-listings.v1.json'), 'listings'),
      list(read('content-sections.v1.json'), 'sections'),
    );
  }

  final Map<String, Map<String, dynamic>> _workouts;
  final Map<String, Map<String, dynamic>> _programs;
  final List<Map<String, dynamic>> _freeListings;
  final List<Map<String, dynamic>> _programListings;
  final List<Map<String, dynamic>> _sections;

  Map<String, dynamic> _workout(String slug) =>
      _workouts[slug] ?? (throw StateError('no content workout "$slug"'));

  Map<String, dynamic> _program(String slug) =>
      _programs[slug] ?? (throw StateError('no content programme "$slug"'));

  String _title(Map<String, dynamic> row, String locale) =>
      ((row['translations'] as Map<String, dynamic>)[locale]
              as Map<String, dynamic>)['title']
          as String;

  /// A workout's title in [locale], as content publishes it.
  String workoutTitle(String slug, String locale) =>
      _title(_workout(slug), locale);

  /// A programme's title in [locale], as content publishes it.
  String programTitle(String slug, String locale) =>
      _title(_program(slug), locale);

  /// `programs.id` of a programme slug (what a section item names).
  String programId(String slug) => _program(slug)['program_id'] as String;

  /// `program_releases.id` of a programme slug (what a route names).
  String programReleaseId(String slug) =>
      _program(slug)['release_id'] as String;

  /// The release's `blocks:workout_blocks(block_kind,items:workout_items(
  /// count))` embed for a workout slug.
  List<Map<String, dynamic>> _blockCounts(Map<String, dynamic> workout) =>
      <Map<String, dynamic>>[
        for (final b in (workout['blocks'] as List<dynamic>))
          <String, dynamic>{
            'block_kind': (b as Map<String, dynamic>)['kind'],
            'items': <Map<String, dynamic>>[
              <String, dynamic>{'count': (b['items'] as List<dynamic>).length},
            ],
          },
      ];

  /// The `free_workout_listings` read (data-access 1.8.0) in [locale], in
  /// the server's order (focus, difficulty, sort order).
  List<FreeWorkoutListing> freeWorkoutListings(String locale) {
    return <FreeWorkoutListing>[
      for (final listing in _freeListings)
        ?FreeWorkoutListing.fromJson(_freeRow(listing, locale)),
    ];
  }

  Map<String, dynamic> _freeRow(Map<String, dynamic> listing, String locale) {
    final workout = _workout(listing['workout'] as String);
    final entitlement = listing['entitlement'];
    return <String, dynamic>{
      'workout_id': workout['workout_id'],
      'focus': listing['focus'],
      'difficulty': listing['difficulty'],
      'sort_order': listing['sort_order'],
      'area': listing['area'],
      'entitlement': entitlement == null
          ? null
          : <String, dynamic>{'key': entitlement},
      'topics': <Map<String, dynamic>>[
        for (final topic
            in (listing['topics'] as List<dynamic>?) ?? const <dynamic>[])
          <String, dynamic>{'topic': topic},
      ],
      'workout': <String, dynamic>{
        'slug': workout['slug'],
        'releases': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': workout['release_id'],
            'estimated_duration_seconds': workout['estimated_duration_seconds'],
            'translations': <Map<String, dynamic>>[
              <String, dynamic>{
                'locale': locale,
                'title': workoutTitle(workout['slug'] as String, locale),
              },
            ],
            'blocks': _blockCounts(workout),
          },
        ],
      },
    };
  }

  /// The `content_sections` rows of [surface] in the 1.8.0 read shape (both
  /// locales; `ContentSection.fromJson` picks one).
  List<Map<String, dynamic>> sectionRows(SectionSurface surface) {
    final wire = switch (surface) {
      SectionSurface.home => 'home',
      SectionSurface.discover => 'discover',
      SectionSurface.topic => 'topic',
      SectionSurface.search => 'search',
    };
    String sectionId(String key) {
      final index = _sections.indexWhere((s) => s['key'] == key);
      return 'c9000000-0000-4000-8000-${(index + 1).toString().padLeft(12, '0')}';
    }

    return <Map<String, dynamic>>[
      for (final section in _sections)
        if (section['surface'] == wire)
          <String, dynamic>{
            'id': sectionId(section['key'] as String),
            'key': section['key'],
            'layout': section['layout'],
            'sort_order': section['sort_order'],
            'parent_section_id': switch (section['parent']) {
              final String parent => sectionId(parent),
              _ => null,
            },
            'translations': <Map<String, dynamic>>[
              for (final MapEntry(:key, :value)
                  in (section['translations'] as Map<String, dynamic>).entries)
                <String, dynamic>{
                  'locale': key,
                  'title': (value as Map<String, dynamic>)['title'],
                  'subtitle': value['subtitle'],
                },
            ],
            'items': <Map<String, dynamic>>[
              for (final (i, item)
                  in (section['items'] as List<dynamic>)
                      .cast<Map<String, dynamic>>()
                      .indexed)
                <String, dynamic>{
                  'sort_order': i + 1,
                  'workout_id': switch (item['workout']) {
                    final String slug => _workout(slug)['workout_id'],
                    _ => null,
                  },
                  'program_id': switch (item['program']) {
                    final String slug => programId(slug),
                    _ => null,
                  },
                  'workout_area': item['workout_area'],
                },
            ],
          },
    ];
  }

  /// The challenge catalog read (data-access 1.10.0) in [locale]: every
  /// listed programme, the personal-plan templates included only when
  /// [withTemplates] (the catalog read filters them out).
  List<ProgramListing> programListings(
    String locale, {
    bool withTemplates = false,
  }) {
    final rows = <ProgramListing>[
      for (final listing in _programListings)
        if (withTemplates || listing['personal_level'] == null)
          ProgramListing.fromReleaseRow(_programRow(listing, locale))!,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return rows;
  }

  /// Every `program_listings` row with its published release
  /// (data-access 1.10.0), the personal-plan templates included: what
  /// onboarding's plan rule reads.
  List<ProgramListingRow> programListingRows() => <ProgramListingRow>[
    for (final listing in _programListings)
      ProgramListingRow(
        programId: programId(listing['program'] as String),
        familyKey: listing['family_key'] as String,
        level: listing['level'] as String,
        personalLevel: listing['personal_level'] as String?,
        personalFocus: listing['personal_focus'] as String?,
        publishedReleaseId: programReleaseId(listing['program'] as String),
      ),
  ];

  Map<String, dynamic> _programRow(
    Map<String, dynamic> listing,
    String locale,
  ) {
    final program = _program(listing['program'] as String);
    final translation =
        (program['translations'] as Map<String, dynamic>)[locale]
            as Map<String, dynamic>;
    return <String, dynamic>{
      'id': program['release_id'],
      'status': 'published',
      'duration_weeks': program['duration_weeks'],
      'sessions_per_week': program['sessions_per_week'],
      'difficulty': program['difficulty'],
      'translations': <Map<String, dynamic>>[
        <String, dynamic>{
          'title': translation['title'],
          'description': translation['description'],
        },
      ],
      'days': <Map<String, dynamic>>[
        for (final d in (program['days'] as List<dynamic>))
          _dayRow(d as Map<String, dynamic>, locale),
      ],
      'program_id': program['program_id'],
      'goal': <String, dynamic>{'code': program['goal']},
      'program': <String, dynamic>{
        'id': program['program_id'],
        'slug': program['slug'],
        'listing': <String, dynamic>{
          'family_key': listing['family_key'],
          'level': listing['level'],
          'focus': listing['focus'],
          'map_style': listing['map_style'],
          'sort_order': listing['sort_order'],
          'personal_level': listing['personal_level'],
          'personal_focus': listing['personal_focus'],
        },
      },
    };
  }

  Map<String, dynamic> _dayRow(Map<String, dynamic> day, String locale) {
    final workout = _workout(day['workout'] as String);
    return <String, dynamic>{
      'id': day['id'],
      'week_number': day['week'],
      'day_number': day['day'],
      'workout_release_id': workout['release_id'],
      'workout': <String, dynamic>{
        'estimated_duration_seconds': workout['estimated_duration_seconds'],
        'translations': <Map<String, dynamic>>[
          <String, dynamic>{
            'title': workoutTitle(workout['slug'] as String, locale),
          },
        ],
        'blocks': _blockCounts(workout),
      },
    };
  }
}

/// The mock backend serving [content]'s challenge catalog and curated
/// sections in place of the two contract-fixture programmes. Everything
/// else (sessions, metrics, enrolment) is the mock's own; a content
/// programme is browsed, not enrolled.
class ContentMockBackend extends MockBackend {
  ContentMockBackend(this.content, {super.clock, super.onboarded}) {
    homeSections = content.sectionRows(SectionSurface.home);
    discoverSections = content.sectionRows(SectionSurface.discover);
    topicSections = content.sectionRows(SectionSurface.topic);
  }

  final AzmContent content;

  @override
  Future<List<ProgramListing>> fetchProgramListings({
    required String locale,
  }) async => content.programListings(locale);

  /// The plain release read, templates included (onboarding resolves the
  /// suggested template's release through it).
  @override
  Future<List<ProgramReleaseView>> fetchPublishedProgramReleases({
    required String locale,
  }) async => <ProgramReleaseView>[
    for (final listing in content.programListings(locale, withTemplates: true))
      listing.release,
  ];

  @override
  Future<List<ProgramListingRow>> fetchProgramListingRows() async =>
      content.programListingRows();

  @override
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  }) async => content.freeWorkoutListings(locale);
}
