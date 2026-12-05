import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/ui/azm_tab_page_header.dart';
import 'package:azm_app/features/programs/presentation/program_cards.dart';
import 'package:azm_app/features/search/application/search_filters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The WCAG contrast ratio of [a] and [b].
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

FreeWorkoutListing _row(String slug, WorkoutFocus focus, [WorkoutArea? area]) =>
    FreeWorkoutListing(
      workoutId: 'w-$slug',
      focus: focus,
      difficulty: ExerciseDifficulty.beginner,
      sortOrder: 1,
      slug: slug,
      workoutReleaseId: 'r-$slug',
      estimatedDurationSeconds: 600,
      title: slug,
      area: area,
    );

/// DR4 (PARITY-AUDIT-2 row DR4; PI2b-F04, DR10b-F02): the search wells,
/// the challenge card's colour pair and the section header's size option.
void main() {
  group('search wells (PI2b-F04, p012)', () {
    final rows = <FreeWorkoutListing>[
      _row('full', WorkoutFocus.fullBody),
      _row('forearm', WorkoutFocus.upperBody, WorkoutArea.forearm),
      _row('glute', WorkoutFocus.lowerBody, WorkoutArea.glute),
      _row('leg', WorkoutFocus.lowerBody, WorkoutArea.leg),
      _row('abs', WorkoutFocus.core, WorkoutArea.abs),
    ];

    test('Full body first, combined areas, empty wells left out', () {
      expect(SearchBrowse.from(rows).wells, <SearchWell>[
        SearchWell.fullBody,
        SearchWell.abs,
        SearchWell.arm,
        SearchWell.gluteLeg,
      ]);
    });

    test('a combined well lists every member area; Full body the focus', () {
      List<String> slugs(SearchWell well) =>
          SearchFilter.well(well).apply(rows).map((r) => r.slug).toList();
      expect(slugs(SearchWell.gluteLeg), <String>['glute', 'leg']);
      expect(slugs(SearchWell.arm), <String>['forearm']);
      expect(slugs(SearchWell.fullBody), <String>['full']);
    });
  });

  test('the card colour holds 4.5:1 as text on the white pill', () {
    for (final gradient in AzmTokens.challengeCardGradients) {
      final color = programCardColor(gradient);
      expect(
        _contrast(color, AzmTokens.surface),
        greaterThanOrEqualTo(4.5),
        reason: '$color',
      );
    }
    expect(programCardColor(AzmTokens.primaryGradient), AzmTokens.action);
  });

  testWidgets('AzmSectionHeader takes a size and keeps titleLarge otherwise', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AzmTheme.light(),
        home: const Scaffold(
          body: Column(
            children: <Widget>[
              AzmSectionHeader(title: 'a'),
              AzmSectionHeader(title: 'b', fontSize: 21),
            ],
          ),
        ),
      ),
    );
    expect(tester.widget<Text>(find.text('a')).style?.fontSize, 19);
    final b = tester.widget<Text>(find.text('b')).style;
    expect(b?.fontSize, 21);
    expect(b?.fontWeight, FontWeight.w700);
  });
}
