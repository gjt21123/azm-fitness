import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/b62_enrolled_map.dart';
import '../support/content_backed.dart';
import '../support/golden_harness.dart';

/// FW-B61-1 on published full-body-28/seven complete days at 425×944.
/// Windows owns each intended image review; never update PNGs on Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);
  final content = AzmContent.load();
  for (final locale in AzmLocales.supported) {
    for (final scale in <double>[1, 2]) {
      for (final collapsed in <bool>[false, true]) {
        testWidgets('B62 ${locale.languageCode} $scale collapsed=$collapsed', (
          tester,
        ) async {
          final fixture = B62MapHarness(content, locale);
          await fixture.pump(tester, scale: scale);
          if (collapsed) await fixture.collapse(tester);
          final name =
              '${locale.languageCode}_${scale == 1 ? 100 : 200}_${collapsed ? 'collapsed' : 'expanded'}';
          Future<void> shot(String state) => expectLater(
            find.byType(AzmApp),
            matchesGoldenFile('goldens/b62_${name}_$state.png'),
          );
          await shot('map');
          await tester.tap(find.byKey(const Key('program-plan-menu')));
          await tester.pumpAndSettle();
          expect(find.byType(PopupMenuItem<VoidCallback>), findsOneWidget);
          await shot('menu');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await openB62Controls(tester);
          await shot('controls');
        });
      }
    }
  }
}
