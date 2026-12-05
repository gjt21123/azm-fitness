import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dr23_challenge_list.dart';
import '../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    for (final tab in <ProgramTab>[
      ProgramTab.all,
      ProgramTab.muscleBuilding,
      ProgramTab.weightLoss,
    ]) {
      testWidgets(
        'DR23 ${locale.languageCode} ${tab.name}: seeded free list, usable map action and back',
        (tester) async {
          await exerciseDr23ChallengeList(tester, locale, tab);
        },
      );
    }
  }
}
