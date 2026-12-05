import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every program card's "Start today" button on Home
/// (`home-challenge-cta-<id>`).
final Finder challengeCtas = find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('home-challenge-cta-'),
);

/// The first of [challengeCtas]. Only evaluate it once one is built: a
/// `.first` finder throws while nothing matches.
final Finder firstChallengeCta = challengeCtas.first;

/// Drags Home's lazily built list (key `home`) until a program card's button
/// is on screen. A drag is not a tap.
Future<void> scrollToFirstChallenge(WidgetTester tester) async {
  final list = find.byKey(const Key('home'));
  for (var step = 0; step < 30; step++) {
    if (challengeCtas.hitTestable().evaluate().isNotEmpty) break;
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
  }
  expect(challengeCtas.hitTestable(), findsWidgets);
}

/// ONB2 (PAR1-Q1): a guest now answers the onboarding questions. Walks them
/// with "Skip" where the step allows it and "Next" otherwise, then waits out
/// "Generating the plan", leaving the tester on "Your plan is ready!".
/// Returns the number of taps.
Future<int> skipGuestOnboardingQuestions(WidgetTester tester) async {
  var taps = 0;
  for (var step = 0; step < 12; step++) {
    final skip = find.byKey(const Key('onboarding-skip'));
    final next = find.byKey(const Key('onboarding-next'));
    final target = skip.evaluate().isNotEmpty
        ? skip
        : next.evaluate().isNotEmpty
        ? next
        : null;
    if (target == null) break;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    taps++;
    await tester.pumpAndSettle();
  }
  return taps;
}
