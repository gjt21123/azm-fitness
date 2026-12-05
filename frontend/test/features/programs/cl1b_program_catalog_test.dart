import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/content_section.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/application/discover_sections.dart';
import 'package:azm_app/features/home/presentation/home_screen.dart';
import 'package:azm_app/features/programs/application/program_catalog.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// CL1b (RFC-0009 §B.3, §C.3.3, §C.3.4; data-access 1.8.0/1.10.0): the
/// catalog read's shape and decoding, families and tabs, the card order
/// with the "for you" pick and a section's order, the Home body-focus
/// order with its fallback, and the level switch's idempotent sequence.
void main() {
  ProgramReleaseView release(String id, {String difficulty = 'beginner'}) =>
      ProgramReleaseView(
        id: id,
        durationWeeks: 4,
        sessionsPerWeek: 3,
        difficulty: difficulty,
        translations: <ProgramTranslation>[ProgramTranslation(title: id)],
      );

  ProgramListing listing(
    String id, {
    required String family,
    ExerciseDifficulty level = ExerciseDifficulty.beginner,
    WorkoutFocus focus = WorkoutFocus.fullBody,
    int order = 1,
    String? goal,
    String? programId,
  }) => ProgramListing(
    release: release(id, difficulty: level.wireValue ?? 'beginner'),
    programId: programId ?? 'p-$id',
    familyKey: family,
    level: level,
    focus: focus,
    mapStyle: ProgramMapStyle.weekGrid,
    sortOrder: order,
    goalCode: goal,
  );

  group('catalog read (data-access 1.10.0)', () {
    test('the select keeps the release parent and adds the listing through '
        'two inner embeds with the personal markers', () {
      const select = SupabaseBackend.programListingSelect;
      expect(select, contains(SupabaseBackend.programReleaseSelect));
      expect(select, contains('program:programs!inner('));
      expect(select, contains('listing:program_listings!inner('));
      expect(select, contains('personal_level'));
      expect(select, contains('goal:goals(code)'));
      expect(
        SupabaseBackend.contentSectionSelect,
        'id,key,layout,sort_order,parent_section_id,'
        'translations:content_section_translations(locale,title,subtitle),'
        'items:content_section_items(sort_order,workout_id,program_id,'
        'workout_area)',
      );
    });

    test('a row decodes with an object or a one-element list embed', () {
      final base = release('r1').toJson();
      final listingJson = <String, dynamic>{
        'family_key': 'core-30',
        'level': 'intermediate',
        'focus': 'core',
        'map_style': 'day_list',
        'sort_order': 10,
        'personal_level': null,
        'personal_focus': null,
      };
      for (final embed in <Object>[
        listingJson,
        <Object>[listingJson],
      ]) {
        final decoded = ProgramListing.fromReleaseRow(<String, dynamic>{
          ...base,
          'program_id': 'p1',
          'goal': <String, dynamic>{'code': 'fat_loss'},
          'program': <String, dynamic>{
            'id': 'p1',
            'slug': 'core-30-intermediate',
            'listing': embed,
          },
        })!;
        expect(decoded.familyKey, 'core-30');
        expect(decoded.level, ExerciseDifficulty.intermediate);
        expect(decoded.focus, WorkoutFocus.core);
        expect(decoded.mapStyle, ProgramMapStyle.dayList);
        expect(decoded.sortOrder, 10);
        expect(decoded.goalCode, 'fat_loss');
        expect(decoded.isPersonalPlan, isFalse);
        expect(decoded.release.id, 'r1');
      }
      expect(
        ProgramListing.fromReleaseRow(<String, dynamic>{
          ...base,
          'program': <String, dynamic>{'id': 'p1', 'listing': null},
        }),
        isNull,
      );
    });

    test('unknown values are data, not a crash', () {
      expect(ProgramMapStyle.fromWire('spiral'), ProgramMapStyle.unknown);
      expect(programLevelFromWire('elite'), ExerciseDifficulty.unknown);
      expect(WorkoutArea.fromWire('forearm'), WorkoutArea.forearm);
      expect(WorkoutArea.fromWire('glute'), WorkoutArea.glute);
      expect(WorkoutArea.fromWire('neck'), WorkoutArea.unknown);
    });

    test('the catalog order is sort_order, then the release id', () {
      final sorted = SupabaseBackend.sortProgramListings(<ProgramListing>[
        listing('b', family: 'f2', order: 2),
        listing('z', family: 'f1', order: 1),
        listing('a', family: 'f3', order: 2),
      ]);
      expect(sorted.map((row) => row.release.id), <String>['z', 'a', 'b']);
    });
  });

  group('families and tabs', () {
    final rows = <ProgramListing>[
      listing(
        'fb-i',
        family: 'full-body-challenge',
        level: ExerciseDifficulty.intermediate,
        order: 2,
      ),
      listing('fb-b', family: 'full-body-challenge', order: 1),
      listing(
        'upper',
        family: 'upper-body-28',
        level: ExerciseDifficulty.intermediate,
        focus: WorkoutFocus.upperBody,
        order: 6,
        goal: 'muscle_gain',
      ),
      listing(
        'core-b',
        family: 'core-burn-14',
        focus: WorkoutFocus.core,
        order: 4,
        goal: 'fat_loss',
      ),
    ];

    test('group by family_key in list order, levels easiest first', () {
      final families = ProgramFamily.group(rows);
      expect(families.map((family) => family.key), <String>[
        'full-body-challenge',
        'core-burn-14',
        'upper-body-28',
      ]);
      final fullBody = families.first;
      expect(fullBody.hasLevels, isTrue);
      expect(fullBody.levels, <ExerciseDifficulty>[
        ExerciseDifficulty.beginner,
        ExerciseDifficulty.intermediate,
      ]);
      expect(
        fullBody.representative(ExerciseDifficulty.intermediate).release.id,
        'fb-i',
      );
      // No member at advanced: the easiest one.
      expect(
        fullBody.representative(ExerciseDifficulty.advanced).release.id,
        'fb-b',
      );
      expect(families[1].hasLevels, isFalse);
      expect(familyOfRelease(families, 'upper')?.key, 'upper-body-28');
      expect(familyOfRelease(families, 'template'), isNull);
    });

    test('the p016 tabs: goal codes and the full-body focus', () {
      final families = ProgramFamily.group(rows);
      List<String> keys(ProgramTab tab) => <String>[
        for (final family in families)
          if (family.matches(tab)) family.key,
      ];
      expect(keys(ProgramTab.all), hasLength(3));
      expect(keys(ProgramTab.muscleBuilding), <String>['upper-body-28']);
      expect(keys(ProgramTab.weightLoss), <String>['core-burn-14']);
      expect(keys(ProgramTab.fullBody), <String>['full-body-challenge']);
    });

    test('cards: the pick first, one per family, the section order, the '
        'enrolled level', () {
      final families = ProgramFamily.group(rows);
      final pick = ForYouPick(
        listing: listing('template', family: 'personal-plan', order: 27),
        personalised: true,
      );
      const profile = Profile(
        userId: 'u',
        locale: 'en',
        timezone: 'Asia/Riyadh',
        unitSystem: UnitSystem.metric,
        fitnessLevel: FitnessLevel.intermediate,
      );
      var cards = challengeCards(
        families: families,
        forYou: pick,
        profile: profile,
      );
      expect(cards.map((card) => card.listing.release.id), <String>[
        'template',
        'fb-i',
        'core-b',
        'upper',
      ]);
      expect(cards.first.forYou, same(pick));
      expect(cards[1].suitsYou, isTrue);

      cards = challengeCards(
        families: families,
        forYou: null,
        profile: null,
        order: <String>['p-upper', 'p-fb-i'],
        enrolledReleaseId: 'fb-i',
      );
      expect(cards.map((card) => card.listing.release.id), <String>[
        'upper',
        'fb-i',
        'core-b',
      ]);
      expect(cards.every((card) => !card.suitsYou), isTrue);

      // The Q-8 challenge pick is its family's card, never shown twice.
      final challenge = ForYouPick(listing: rows[1], personalised: false);
      cards = challengeCards(
        families: families,
        forYou: challenge,
        profile: null,
        tab: ProgramTab.fullBody,
      );
      expect(cards.map((card) => card.listing.release.id), <String>['fb-b']);
      expect(cards.single.forYou, same(challenge));
    });
  });

  group('sections (RFC-0009 §C.3.4)', () {
    Map<String, dynamic> row({
      required String key,
      List<Map<String, dynamic>> items = const <Map<String, dynamic>>[],
      List<Map<String, dynamic>> translations = const <Map<String, dynamic>>[
        <String, dynamic>{'locale': 'en', 'title': 'Title', 'subtitle': null},
      ],
      String layout = 'rows',
      int order = 1,
    }) => <String, dynamic>{
      'id': 'id-$key',
      'key': key,
      'layout': layout,
      'sort_order': order,
      'parent_section_id': null,
      'translations': translations,
      'items': items,
    };

    test('the locale title, else the other; items sorted; unknown layout', () {
      final section = ContentSection.fromJson(
        row(
          key: 'home-x',
          layout: 'hexagons',
          items: <Map<String, dynamic>>[
            <String, dynamic>{'sort_order': 2, 'workout_area': 'glute'},
            <String, dynamic>{'sort_order': 1, 'program_id': 'p1'},
          ],
        ),
        'ar',
      );
      expect(section.title, 'Title');
      expect(section.layout, SectionLayout.unknown);
      expect(section.items.map((item) => item.sortOrder), <int>[1, 2]);
      expect(section.items.last.workoutArea, WorkoutArea.glute);
    });

    test('the carousel order from the section; null without it', () {
      final sections = SectionSet(<ContentSection>[
        ContentSection.fromJson(
          row(
            key: homeChallengesSectionKey,
            items: <Map<String, dynamic>>[
              <String, dynamic>{'sort_order': 1, 'program_id': 'p2'},
              <String, dynamic>{'sort_order': 2, 'workout_area': 'abs'},
              <String, dynamic>{'sort_order': 3, 'program_id': 'p1'},
            ],
          ),
          'en',
        ),
      ]);
      expect(sectionProgramOrder(sections, homeChallengesSectionKey), <String>[
        'p2',
        'p1',
      ]);
      expect(
        sectionProgramOrder(SectionSet.empty, homeChallengesSectionKey),
        isNull,
      );
    });

    test('body focus: the section order first, then the built-in order; '
        'the built-in seven alone without the section', () {
      expect(homeBodyFocusOrder(SectionSet.empty), <DiscoverArea>[
        DiscoverArea.abs,
        DiscoverArea.arm,
        DiscoverArea.forearm,
        DiscoverArea.chest,
        DiscoverArea.leg,
        DiscoverArea.glute,
        DiscoverArea.shoulderBack,
      ]);
      final sections = SectionSet(<ContentSection>[
        ContentSection.fromJson(
          row(
            key: homeBodyFocusSectionKey,
            layout: 'tabs',
            items: <Map<String, dynamic>>[
              <String, dynamic>{'sort_order': 1, 'workout_area': 'glute'},
              <String, dynamic>{'sort_order': 2, 'workout_area': 'neck'},
              <String, dynamic>{'sort_order': 3, 'workout_area': 'chest'},
            ],
          ),
          'en',
        ),
      ]);
      expect(homeBodyFocusOrder(sections), <DiscoverArea>[
        DiscoverArea.glute,
        DiscoverArea.chest,
        DiscoverArea.abs,
        DiscoverArea.arm,
        DiscoverArea.forearm,
        DiscoverArea.leg,
        DiscoverArea.shoulderBack,
      ]);
    });
  });

  group('mock catalog', () {
    test('the two fixture programmes are one-level families; programLevels '
        'adds two siblings and one template', () async {
      final plain = MockBackend();
      final rows = await plain.fetchProgramListings(locale: 'en');
      expect(rows.map((row) => row.familyKey), <String>[
        'home-start',
        'strength-plus',
      ]);
      expect(
        await plain.fetchPersonalPlanListing(
          locale: 'en',
          level: 'beginner',
          focus: 'full_body',
        ),
        isNull,
      );

      final levels = MockBackend(programLevels: true);
      final all = await levels.fetchProgramListings(locale: 'ar');
      expect(all, hasLength(4));
      expect(all.any((row) => row.isPersonalPlan), isFalse);
      final family = ProgramFamily.group(all).first;
      expect(family.levels, <ExerciseDifficulty>[
        ExerciseDifficulty.beginner,
        ExerciseDifficulty.intermediate,
        ExerciseDifficulty.advanced,
      ]);
      final template = await levels.fetchPersonalPlanListing(
        locale: 'en',
        level: 'beginner',
        focus: 'full_body',
      );
      expect(template?.isPersonalPlan, isTrue);
      expect(
        template?.release.id,
        ProgramListingFixtures.personalPlanReleaseId,
      );
      // The release list is the catalog's releases.
      expect(
        (await levels.fetchPublishedProgramReleases(locale: 'en'))
            .map((row) => row.id),
        all.map((row) => row.release.id),
      );
    });

    test('a forced failure on the release list fails the catalog read', () {
      final backend = MockBackend()
        ..failNextWithKind(
          MockOperation.fetchPublishedProgramReleases,
          AzmErrorKind.network,
        );
      expect(
        backend.fetchProgramListings(locale: 'en'),
        throwsA(isA<AzmFailure>()),
      );
    });
  });

  group('for-you pick', () {
    test('the template when one is listed for the rule, else null without '
        'the full-body challenge family', () async {
      final h = WorkoutHarness(backend: MockBackend(programLevels: true));
      addTearDown(h.dispose);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      final pick = await h.container.read(forYouPickProvider.future);
      expect(pick?.personalised, isTrue);
      expect(
        pick?.listing.release.id,
        ProgramListingFixtures.personalPlanReleaseId,
      );

      final plain = WorkoutHarness();
      addTearDown(plain.dispose);
      await plain.container.read(sessionControllerProvider.notifier).signIn();
      expect(await plain.container.read(forYouPickProvider.future), isNull);
    });
  });

  group('level switch (RFC-0009 §C.3.3)', () {
    late _RecordingBackend backend;
    late WorkoutHarness h;

    setUp(() async {
      backend = _RecordingBackend();
      h = WorkoutHarness(backend: backend);
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await h.enroll();
    });

    tearDown(() => h.dispose());

    Future<String> activeEnrollmentId() async =>
        (await backend.fetchActiveEnrollment(locale: 'en'))!.id;

    test('leave, then enrol the sibling with a fresh id', () async {
      final controller = h.container.read(
        levelSwitchControllerProvider.notifier,
      );
      final before = await activeEnrollmentId();
      final switched = await controller.switchTo(
        enrollmentId: before,
        targetReleaseId: ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
      expect(switched, isTrue);
      final active = await backend.fetchActiveEnrollment(locale: 'en');
      expect(
        active?.release.id,
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
      expect(backend.enrollIds, hasLength(2));
      expect(backend.enrollIds.last, isNot(Fixture.clientEnrollmentId));
      expect(h.container.read(levelSwitchControllerProvider).busy, isFalse);
    });

    test('offline before anything changed: the enrolment stays', () async {
      final controller = h.container.read(
        levelSwitchControllerProvider.notifier,
      );
      final before = await activeEnrollmentId();
      backend.failNextWithKind(
        MockOperation.leaveProgram,
        AzmErrorKind.network,
      );
      final switched = await controller.switchTo(
        enrollmentId: before,
        targetReleaseId: ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
      expect(switched, isFalse);
      final state = h.container.read(levelSwitchControllerProvider);
      expect(state.failure?.kind, AzmErrorKind.network);
      expect(state.leftPrevious, isFalse);
      expect(await activeEnrollmentId(), before);
    });

    test('an enrol failure after the leave: Retry reuses the same id and '
        'does not leave again', () async {
      final controller = h.container.read(
        levelSwitchControllerProvider.notifier,
      );
      final before = await activeEnrollmentId();
      backend.failNextWithKind(
        MockOperation.enrollInProgram,
        AzmErrorKind.network,
      );
      expect(
        await controller.switchTo(
          enrollmentId: before,
          targetReleaseId:
              ProgramListingFixtures.homeStartIntermediateReleaseId,
        ),
        isFalse,
      );
      expect(
        h.container.read(levelSwitchControllerProvider).leftPrevious,
        isTrue,
      );
      expect(await backend.fetchActiveEnrollment(locale: 'en'), isNull);
      final firstId = backend.enrollIds.last;

      expect(
        await controller.switchTo(
          enrollmentId: before,
          targetReleaseId:
              ProgramListingFixtures.homeStartIntermediateReleaseId,
        ),
        isTrue,
      );
      expect(backend.enrollIds.last, firstId);
      expect(backend.leaveCount, 1);
      expect(
        (await backend.fetchActiveEnrollment(locale: 'en'))?.release.id,
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
    });

    test(
      'a leave already applied (ENROLLMENT_NOT_ACTIVE) carries on',
      () async {
        final controller = h.container.read(
          levelSwitchControllerProvider.notifier,
        );
        final before = await activeEnrollmentId();
        // The leave was applied but its answer lost: the server now answers
        // the repeat with ENROLLMENT_NOT_ACTIVE.
        await backend.leaveProgram(enrollmentId: before);
        expect(
          await controller.switchTo(
            enrollmentId: before,
            targetReleaseId: ProgramListingFixtures.homeStartAdvancedReleaseId,
          ),
          isTrue,
        );
        expect(
          (await backend.fetchActiveEnrollment(locale: 'en'))?.release.id,
          ProgramListingFixtures.homeStartAdvancedReleaseId,
        );
      },
    );

    test('the published list derives from the catalog', () async {
      final releases = await h.container.read(publishedProgramsProvider.future);
      expect(releases, hasLength(4));
    });
  });
}

/// Records the enrol ids and counts the leaves that reached the mock.
class _RecordingBackend extends MockBackend {
  _RecordingBackend() : super(programLevels: true);

  final List<String> enrollIds = <String>[];
  int leaveCount = 0;

  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) {
    enrollIds.add(clientEnrollmentId);
    return super.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: programReleaseId,
    );
  }

  @override
  Future<LeaveProgramResult> leaveProgram({required String enrollmentId}) {
    leaveCount++;
    return super.leaveProgram(enrollmentId: enrollmentId);
  }
}
