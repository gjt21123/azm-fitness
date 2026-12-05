import 'package:azm_app/features/workout/presentation/exercise_info_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr20_info_sheet.dart';
import '../support/golden_harness.dart';

/// Windows coordinator renders/reviews these baselines, then reruns without
/// --update-goldens. No Linux PNGs are committed. Genuine AZM catalogue text,
/// unbound Video slot, and explicitly unavailable anatomy/tutorial wells.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in <Locale>[const Locale('ar'), const Locale('en')]) {
    final l = locale.languageCode;
    for (final tab in ExerciseInfoTab.values) {
      testWidgets('DR20 edit ${tab.name} $l 425 (p029–p031)', (tester) async {
        final h = Dr20Harness(locale);
        await h.pump(tester, editing: true);
        await h.tap(tester, 'exercise-info-tab-${tab.name}');
        expect(find.byType(CheckedModeBanner), findsNothing);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/dr20_edit_${tab.name}_${l}_425.png'),
        );
      });
      testWidgets('DR20 ${tab.name} $l 320 200%', (tester) async {
        final h = Dr20Harness(locale);
        await h.pump(tester, width: 320, height: 568, scale: 2);
        await h.tap(tester, 'exercise-info-tab-${tab.name}');
        expect(find.byType(CheckedModeBanner), findsNothing);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/dr20_${tab.name}_${l}_320_200.png'),
        );
      });
    }
    testWidgets('DR20 player Video $l 425 (p101)', (tester) async {
      final h = Dr20Harness(locale);
      await h.pump(tester, navigable: false, initialIndex: 1);
      expect(find.byKey(const Key('exercise-info-replace')), findsNothing);
      expect(find.byKey(const Key('exercise-info-position')), findsNothing);
      expect(find.byType(CheckedModeBanner), findsNothing);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/dr20_player_video_${l}_425.png'),
      );
    });
  }
}
