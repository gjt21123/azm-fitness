import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr19_paused_flow.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

// Windows coordinator renders and reviews these; never commit Linux PNGs.
void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    testWidgets('DR19 nonzero paused timed work ${locale.languageCode} 425dp', (
      tester,
    ) async {
      final h = WorkoutHarness();
      addTearDown(h.dispose);
      final semantics = tester.ensureSemantics();

      await startDr19TimedFlow(tester, h, locale);
      await advanceDr19(tester, h, 18);
      await tapDr19Action(
        tester,
        locale.languageCode == 'ar' ? 'إيقاف مؤقت' : 'PAUSE',
      );
      expect(dr19Fill(tester), closeTo(0.3, 0.00001));
      await expectLater(
        find.byType(AzmApp),
        matchesGoldenFile(
          'goldens/dr19_paused_progress_${locale.languageCode}_425.png',
        ),
      );
      await h.settle();
      h.dispose();
      semantics.dispose();
    });
  }
}
