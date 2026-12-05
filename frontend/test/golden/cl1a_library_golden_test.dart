import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// CL1a (RFC-0009 §I; 1.8.0 `p077`): the add sheet searched by a word only
/// per-side and alias entries share, showing the «لكل جانب» / "each side"
/// hint, and the exercise detail with a generic placeholder bound as its
/// neutral slot (RFC-0009 §F), in Arabic RTL and English LTR at 100 % and
/// 200 % on a 360 × 780 dp phone. Rendered on Windows (`flutter.yml` golden
/// policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/cl1a_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('CL1a ($l, $s %)', () {
        setUp(() => h = WorkoutHarness());
        tearDown(() => h.dispose());

        testWidgets('add sheet, per-side rows (p077)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutEditLocation());
          await tester.pumpAndSettle();
          // «لانجز» / "lunge" are aliases or names of both per-side lunges.
          await tester.enterText(
            find.byKey(const Key('custom-add-search')),
            l == 'ar' ? 'لانجز' : 'lunge',
          );
          await tester.pumpAndSettle();
          await shot('add_sheet_per_side_${l}_$s');
        });

        testWidgets('exercise detail, neutral slot first', (tester) async {
          h.backend.exerciseMediaSlots['0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10'] =
              const <ExerciseMediaSlot>[
                ExerciseMediaSlot(
                  modelVariant: ModelVariant.neutral,
                  mediaRole: MediaRole.primaryImage,
                  asset: MediaAsset(
                    storageProvider: MediaStorageProvider.bundledPlaceholder,
                    placeholderKey: 'placeholder_leg_stretch',
                    mediaKind: MediaKind.image,
                  ),
                ),
              ];
          await pumpApp(tester, locale, textScale: scale);
          go('${AzmRoutes.exercisesPath}/5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01');
          await tester.pumpAndSettle();
          await shot('detail_slot_${l}_$s');
        });
      });
    }
  }
}
