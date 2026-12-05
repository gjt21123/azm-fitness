import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr16_resume_preview.dart';
import '../support/dr16_history_preview.dart';
import '../support/golden_harness.dart';

/// Windows coordinator renders and reviews these PNGs. The shared scenario
/// verifies an actual paused session and canPop before capturing.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    testWidgets('DR16 populated History intro ${locale.languageCode}', (
      tester,
    ) async {
      await pumpDr16HistoryPreview(
        tester,
        locale,
        notes: dr16OwnedHistoryNotes(locale),
      );
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile(
          'goldens/dr16_history_intro_${locale.languageCode}_425_100.png',
        ),
      );
    });

    for (final scale in <double>[1, 2]) {
      testWidgets('DR16 resumed programme ${locale.languageCode} at $scale', (
        tester,
      ) async {
        await pumpDr16ResumePreview(tester, locale, textScale: scale);
        await expectLater(
          find.byType(AzmApp),
          matchesGoldenFile(
            'goldens/dr16_resume_${locale.languageCode}_425_${(scale * 100).round()}.png',
          ),
        );
      });
    }
  }
}
