import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr15_card_visuals.dart';
import '../support/golden_harness.dart';

// Windows only: share exact assertions with the PNG-free cloud measurements.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    testWidgets('DR15 personalised list ${locale.languageCode} 425 All', (
      tester,
    ) async {
      await exerciseDr15PersonalCard(
        tester,
        locale,
        listTab: ProgramTab.all,
        capture: () => expectLater(
          find.byType(AzmApp),
          matchesGoldenFile(
            'goldens/dr15_personal_list_${locale.languageCode}_capture_100.png',
          ),
        ),
      );
    });

    testWidgets(
      'DR15 R2 muscleBuilding ${locale.languageCode} 425 legacy missing membership',
      (tester) async {
        await exerciseDr15PersonalCard(
          tester,
          locale,
          listTab: ProgramTab.muscleBuilding,
          capture: () => expectLater(
            find.byType(AzmApp),
            matchesGoldenFile(
              'goldens/dr15_muscle_list_${locale.languageCode}_capture_100.png',
            ),
          ),
        );
      },
    );

    for (final scale in <double>[1, 2]) {
      testWidgets('B57 approved p057 ${locale.languageCode} $scale', (
        tester,
      ) async {
        await exerciseDr15PersonalCard(
          tester,
          locale,
          listTab: ProgramTab.muscleBuilding,
          approvedMembership: true,
          scale: scale,
          capture: () => expectLater(
            find.byType(AzmApp),
            matchesGoldenFile(
              'goldens/b57_approved_p057_${locale.languageCode}_${(scale * 100).round()}.png',
            ),
          ),
        );
      });
    }

    for (final width in AzmGoldenWidth.values) {
      for (final scale in <double>[1, 2]) {
        final name =
            '${locale.languageCode}_${width.name}_${(scale * 100).round()}';
        testWidgets('DR15 personalised Home $name', (tester) async {
          await exerciseDr15PersonalCard(
            tester,
            locale,
            width: width,
            scale: scale,
            capture: () => expectLater(
              find.byType(AzmApp),
              matchesGoldenFile('goldens/dr15_personal_home_$name.png'),
            ),
          );
        });
      }
    }
  }
}
