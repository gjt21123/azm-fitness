import 'package:azm_app/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr14_fresh_level.dart';
import '../support/golden_harness.dart';

/// Exact missing d008 state: first guest entry, no level selected, grey NEXT.
/// Windows owns committed baselines; render Linux evidence outside the repo.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final language in ['en', 'ar']) {
    testWidgets('fresh d008 unselected $language at 425 dp', (tester) async {
      await pumpDr14FreshLevel(tester, Locale(language));
      const directory = String.fromEnvironment(
        'DR14_GOLDEN_DIR',
        defaultValue: 'goldens',
      );
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile(
          '$directory/dr14_onboarding_level_fresh_${language}_425.png',
        ),
      );
    });
  }
}
