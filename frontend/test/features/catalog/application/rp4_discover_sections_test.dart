import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/catalog/application/discover_sections.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/discover_test_helpers.dart';

FreeWorkoutListing listing(
  String slug, {
  WorkoutFocus focus = WorkoutFocus.fullBody,
  ExerciseDifficulty difficulty = ExerciseDifficulty.beginner,
  int seconds = 900,
  String? entitlement,
}) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: focus,
  difficulty: difficulty,
  sortOrder: 1,
  slug: slug,
  area: testAreaOfSlug(slug),
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: seconds,
  title: slug,
  entitlementKey: entitlement,
);

/// RP4: how Discover groups the one listing read (d067/d068).
void main() {
  test('the listing area comes from the server, not the slug (BEP1c)', () {
    expect(WorkoutArea.fromWire('abs'), WorkoutArea.abs);
    expect(WorkoutArea.fromWire('shoulder_back'), WorkoutArea.shoulderBack);
    expect(WorkoutArea.fromWire(null), isNull);
    // CL1b: `glute` and `forearm` are known since RFC-0009 M2.
    expect(WorkoutArea.fromWire('glute'), WorkoutArea.glute);
    expect(WorkoutArea.fromWire('neck'), WorkoutArea.unknown);
    FreeWorkoutListing withArea(String slug, WorkoutArea? area) =>
        FreeWorkoutListing(
          workoutId: 'w-$slug',
          focus: WorkoutFocus.core,
          difficulty: ExerciseDifficulty.beginner,
          sortOrder: 1,
          slug: slug,
          workoutReleaseId: 'r-$slug',
          estimatedDurationSeconds: 600,
          title: slug,
          area: area,
        );
    expect(DiscoverArea.of(withArea('x', WorkoutArea.leg)), DiscoverArea.leg);
    expect(
      DiscoverArea.of(withArea('x', WorkoutArea.shoulderBack)),
      DiscoverArea.shoulderBack,
    );
    // A slug that looks like an area no longer makes one.
    expect(DiscoverArea.of(withArea('abs-beginner', null)), isNull);
    // A value appended after this build shipped is in no tab.
    expect(DiscoverArea.of(withArea('x', WorkoutArea.unknown)), isNull);
    expect(DiscoverArea.fromQuery('chest'), DiscoverArea.chest);
    expect(DiscoverArea.fromQuery('nope'), isNull);
  });

  test('an empty listing has no section', () {
    final sections = DiscoverSections.from(const <FreeWorkoutListing>[]);
    expect(sections.featured, isNull);
    expect(sections.picks, isEmpty);
    expect(sections.groups, isEmpty);
    expect(sections.total, 0);
  });

  test('the banner, picks, beginners and fast rows', () {
    final rows = <FreeWorkoutListing>[
      listing(
        'full-int',
        difficulty: ExerciseDifficulty.intermediate,
        seconds: 1200,
      ),
      listing('full-a', seconds: 1020),
      listing('full-b', seconds: 960),
      listing('upper-a', focus: WorkoutFocus.upperBody, seconds: 600),
      listing('core-a', focus: WorkoutFocus.core, seconds: 240),
      listing('core-b', focus: WorkoutFocus.core, seconds: 360),
    ];
    final sections = DiscoverSections.from(rows);

    expect(sections.featured!.slug, 'full-a');
    expect(sections.total, 6);
    // One per focus in turn, without the banner's workout.
    expect(sections.picks.map((row) => row.slug), <String>[
      'full-int',
      'upper-a',
      'core-a',
      'full-b',
    ]);
    expect(
      sections.beginners.every(
        (row) => row.difficulty == ExerciseDifficulty.beginner,
      ),
      isTrue,
    );
    expect(sections.fast.map((row) => row.slug), <String>[
      'core-a',
      'core-b',
      'upper-a',
      'full-b',
    ]);
  });

  test('body focus uses the CNT1 areas when the content has them', () {
    final sections = DiscoverSections.from(<FreeWorkoutListing>[
      listing('full-body-a'),
      listing('leg-beginner', focus: WorkoutFocus.lowerBody),
      listing('abs-beginner', focus: WorkoutFocus.core),
      listing(
        'abs-advanced',
        focus: WorkoutFocus.core,
        difficulty: ExerciseDifficulty.advanced,
      ),
    ]);
    // PI3 (p091): the combined tiles in the reference's order; legs are
    // under "Glutes & legs".
    expect(sections.groups.map((group) => group.group), <DiscoverAreaGroup>[
      DiscoverAreaGroup.gluteLeg,
      DiscoverAreaGroup.abs,
    ]);
    expect(sections.groups.last.listings, hasLength(2));
    expect(sections.groups.last.query, <String, String>{'area': 'abs'});
    expect(sections.groups.first.query, <String, String>{'area': 'gluteLeg'});
  });

  test('without areas, body focus falls back to the focus values', () {
    final sections = DiscoverSections.from(<FreeWorkoutListing>[
      listing('full-body-a'),
      listing('core-a', focus: WorkoutFocus.core),
    ]);
    expect(sections.groups.map((group) => group.focus), <WorkoutFocus>[
      WorkoutFocus.fullBody,
      WorkoutFocus.core,
    ]);
    expect(sections.groups.last.query, <String, String>{'focus': 'core'});
  });
}
