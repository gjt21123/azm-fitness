import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/dr20_filter_sheet.dart';
import '../support/golden_harness.dart';
import '../support/rx1_catalog.dart';
import '../support/workout_test_harness.dart';

/// RX1 (1.8.0 `p026`–`p028`): the replace sheet, its filter sheet and the
/// edit page with a replaced item, in Arabic RTL and English LTR at a
/// 360 × 780 dp phone. Rendered on Windows (`flutter.yml` golden policy);
/// no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';

  late WorkoutHarness h;

  Future<void> edit(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await h.enroll();
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('workout-preview-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-preview-edit')));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/rx1_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('RX1 ($l)', () {
      setUp(
        () => h = WorkoutHarness(
          overrides: <Override>[
            replaceCatalogProvider.overrideWith(
              (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
            ),
          ],
        ),
      );
      tearDown(() => h.dispose());

      testWidgets('replace sheet', (tester) async {
        await edit(tester, locale);
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await shot('replace_sheet_${l}_100');
      });

      testWidgets('filter sheet', (tester) async {
        await edit(tester, locale);
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tap(tester, 'replace-filter');
        await tap(tester, 'replace-filter-difficulty-beginner');
        await shot('replace_filter_${l}_100');
      });

      testWidgets('p028 real route before and after draft removal', (
        tester,
      ) async {
        await edit(tester, locale);
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tap(tester, 'replace-filter');
        await shot('active_before_${l}_100');
        await tap(tester, 'replace-filter-active-area-remove');
        await shot('active_after_${l}_100');
      });

      for (final large in <bool>[false, true]) {
        testWidgets(
          'p028 local fixture before and after removal large=$large',
          (tester) async {
            await pumpDr20Filter(tester, h, locale, large: large);
            final suffix = large ? '320_200' : '425_100';
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(
                'goldens/rx1_fixture_active_before_${l}_$suffix.png',
              ),
            );
            await tap(tester, 'replace-filter-active-area-remove');
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(
                'goldens/rx1_fixture_active_after_${l}_$suffix.png',
              ),
            );
            expect(tester.takeException(), isNull);
          },
        );
      }

      testWidgets('edit page with a replaced item', (tester) async {
        await edit(tester, locale);
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tap(tester, 'replace-recommended-${Rx1Catalog.wallSit}');
        await shot('edit_replaced_${l}_100');
      });
    });
  }
}
