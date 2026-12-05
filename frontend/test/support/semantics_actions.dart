import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA2: activates [finder]'s semantics node the way TalkBack or VoiceOver
/// does (a double tap is [SemanticsAction.tap] on the node, not a pointer
/// event), after checking the node offers that action at all. A widget that
/// wraps an `InkWell` in `Semantics(excludeSemantics: true)` without its own
/// `onTap` passes a pointer `tester.tap` but fails here.
Future<void> semanticsTap(WidgetTester tester, Finder finder) async {
  final node = tester.getSemantics(finder);
  expect(
    node.getSemanticsData().hasAction(SemanticsAction.tap),
    isTrue,
    reason: 'the screen-reader node of $finder has no tap action',
  );
  node.owner!.performAction(node.id, SemanticsAction.tap);
  await tester.pumpAndSettle();
}
