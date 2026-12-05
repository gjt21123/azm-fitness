import 'package:azm_app/core/models/free_workout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// RP4: the Discover tab is one tall scrolling page (d067/d068), so a
/// section below the fold is scrolled into view before it is tapped.
Future<void> scrollDiscoverTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('discover-content')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// Scrolls Discover to the "all free workouts" banner and opens the list.
Future<void> openFreeWorkoutsFromDiscover(WidgetTester tester) async {
  await scrollDiscoverTo(tester, find.byKey(const Key('free-workouts-entry')));
  await tester.tap(find.byKey(const Key('free-workouts-entry')));
  await tester.pumpAndSettle();
}

/// The free-workout list's rows are the reference's 112 dp rows (RP4), so a
/// row past the second is scrolled into view before it is checked.
Future<void> scrollFreeWorkoutListTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('free-workouts-list')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// The server `area` (data-access 1.5.0) of a test listing named after CNT1's
/// `<area>-<level>` slugs, so the area tabs keep their fixtures; any other
/// slug has none, like the eleven 1.0.0 listings on development.
WorkoutArea? testAreaOfSlug(String slug) {
  final match = RegExp(
    r'^(abs|chest|arm|leg|shoulder-back)-(beginner|intermediate|advanced)$',
  ).firstMatch(slug);
  return match == null
      ? null
      : WorkoutArea.fromWire(match.group(1)!.replaceAll('-', '_'));
}
