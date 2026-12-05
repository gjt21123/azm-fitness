import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// CL1a on screen, in English LTR and Arabic RTL: the add sheet (p077) says
/// when a target is done on each side, finds an exercise by an alias, and
/// the exercise detail shows an approved neutral slot before the release's
/// placeholder (RFC-0009 §F).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  final deadBug = CustomWorkoutFixtures.exerciseIdOf('dead-bug')!;
  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  for (final (locale, perSide, alias, deadBugAlias)
      in <(Locale, String, String, String)>[
        (AzmLocales.english, '· each side', 'air squat', 'DEADBUG'),
        (AzmLocales.arabic, '· لكل جانب', 'قُرْفُصاء', 'الحَشَرة الميتة'),
      ]) {
    final code = locale.languageCode;

    testWidgets('the add sheet marks a per-side target and finds an alias '
        '($code)', (tester) async {
      await pumpApp(tester, locale);
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-add-sheet')), findsOneWidget);

      // Only the dead bug's alias matches, so its row is on screen (ranked,
      // so under «مستحسن» and «الكل»).
      await tester.enterText(
        find.byKey(const Key('custom-add-search')),
        deadBugAlias,
      );
      await tester.pumpAndSettle();
      final hint = find.byKey(Key('custom-add-per-side-$deadBug'));
      expect(hint, findsNWidgets(2));
      expect(tester.widget<Text>(hint.first).data, perSide);

      await tester.enterText(find.byKey(const Key('custom-add-search')), alias);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('custom-add-all-$squat')), findsOneWidget);
      expect(find.byKey(Key('custom-add-all-$deadBug')), findsNothing);
      expect(
        find.byKey(Key('custom-add-per-side-$squat')),
        findsNothing,
        reason: 'the squat is not per side',
      );
    });

    testWidgets('the exercise detail shows the neutral slot first ($code)', (
      tester,
    ) async {
      const exerciseId = '0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10';
      const releaseId = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
      h.backend.exerciseMediaSlots[exerciseId] = const <ExerciseMediaSlot>[
        ExerciseMediaSlot(
          modelVariant: ModelVariant.neutral,
          mediaRole: MediaRole.primaryImage,
          asset: MediaAsset(
            storageProvider: MediaStorageProvider.bundledPlaceholder,
            placeholderKey: 'placeholder_leg_training',
            mediaKind: MediaKind.image,
          ),
        ),
      ];
      await pumpApp(tester, locale);
      go('${AzmRoutes.exercisesPath}/$releaseId');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('exercise-detail')), findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('placeholder_leg_training')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('placeholder_bodyweight_squat')),
        findsNothing,
      );
      semantics.dispose();
    });
  }
}
