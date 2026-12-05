import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';
import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() => registerReplacementRouteTests();

void registerReplacementRouteTests({bool captureLargeRoute = false}) {
  if (const bool.fromEnvironment('AZM_ROUTE_TEST_FONTS', defaultValue: true)) {
    setUpAll(loadAzmGoldenFonts);
  }
  const item = 'c1000000-0000-4000-8000-000000000041';
  for (final locale in AzmLocales.supported) {
    for (final large in captureLargeRoute ? [true] : [false, true]) {
      testWidgets('real replacement route ${locale.languageCode} large=$large', (
        tester,
      ) async {
        final h = WorkoutHarness(
          overrides: [
            replaceCatalogProvider.overrideWith(
              (ref, locale) async => Rx1Catalog.rows(arabic: locale == 'ar'),
            ),
          ],
        );
        addTearDown(h.dispose);
        final width = large ? 320.0 : 425.0;
        tester.view.physicalSize = Size(width * 3, (large ? 568 : 920) * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await h.enroll();
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: const AzmApp(),
          ),
        );
        await tester.pumpAndSettle();
        h.container
            .read(routerProvider)
            .go(workoutPreviewLocation(Fixture.dayTwo));
        await tester.pumpAndSettle();

        Future<void> tap(String key) async {
          final finder = find.byKey(Key(key));
          if ((key == 'replace-filter' || key == 'replace-clear') &&
              find.byKey(const Key('replace-sheet')).evaluate().isNotEmpty) {
            await tester.drag(
              find.byKey(const Key('replace-sheet')),
              const Offset(0, 2000),
            );
            await tester.pumpAndSettle();
          }
          if (finder.evaluate().isEmpty &&
              find.byKey(const Key('replace-sheet')).evaluate().isNotEmpty) {
            await tester.scrollUntilVisible(
              finder,
              100,
              scrollable: find
                  .descendant(
                    of: find.byKey(const Key('replace-sheet')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
          }
          await Scrollable.ensureVisible(
            tester.element(finder),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        void healthy() => expect(tester.takeException(), isNull);
        Future<void> control(String key) async {
          final finder = find.byKey(Key(key));
          final initialRect = tester.getRect(finder);
          await Scrollable.ensureVisible(
            tester.element(finder),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.bottom, lessThanOrEqualTo(large ? 568 : 920));
          for (final element
              in find
                  .descendant(of: finder, matching: find.byType(RichText))
                  .evaluate()) {
            expect(
              (element.renderObject! as RenderParagraph).didExceedMaxLines,
              isFalse,
            );
          }
          debugPrint(
            'DR20 route ${locale.languageCode} large=$large $key initial=$initialRect visible=$rect',
          );
        }

        bool unchanged() => h.replacementsStore.value.values.every(
          (entries) => entries.isEmpty,
        );

        await tap('workout-preview-edit');
        await control('workout-edit-reset');
        final editContext = tester.element(
          find.byKey(const Key('workout-edit-about')),
        );
        expect(
          Directionality.of(editContext),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        final title = find.text(AppL10n.of(editContext).pf1EditPlan);
        final titleParagraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        expect(titleParagraph.didExceedMaxLines, isFalse);
        debugPrint(
          'DR20 route ${locale.languageCode} large=$large appBar=${tester.getRect(find.byType(AppBar))}',
        );
        if (captureLargeRoute) {
          await expectLater(
            find.byType(AzmApp),
            matchesGoldenFile(
              'goldens/dr20_route_edit_${locale.languageCode}_320_200.png',
            ),
          );
        }
        await control('workout-edit-about');

        healthy();
        await tap('workout-edit-about');
        healthy();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap('workout-edit-replace-$item');
        if (captureLargeRoute) {
          await expectLater(
            find.byType(AzmApp),
            matchesGoldenFile(
              'goldens/dr20_route_replace_${locale.languageCode}_320_200.png',
            ),
          );
        }
        await control('replace-filter');
        await control('replace-clear');
        healthy();
        expect(unchanged(), isTrue);
        await tap('replace-filter');
        debugPrint(
          'DR20 route ${locale.languageCode} large=$large filterCount=${tester.getRect(find.byKey(const Key("replace-filter-count")))}',
        );
        final count = find.byKey(const Key('replace-filter-count'));
        final originalCount = tester.widget<Text>(count).data;
        await tap('replace-filter-active-area-label');
        expect(tester.widget<Text>(count).data, originalCount);
        await control('replace-filter-active-area-remove');
        await tap('replace-filter-active-area-remove');
        expect(tester.widget<Text>(count).data, isNot(originalCount));
        await control('replace-filter-save');
        await control('replace-filter-cancel');
        healthy();
        await tap('replace-filter-cancel');
        await tap('replace-clear');
        expect(unchanged(), isTrue);
        await tap('replace-filter');
        await tap('replace-filter-area-abs');
        await tap('replace-filter-reset');
        await tap('replace-filter-area-abs');
        await tap('replace-filter-save');
        expect(find.byKey(const Key('replace-chip-area')), findsOneWidget);
        expect(h.editsStore.value, isEmpty);
        await tap('replace-filter');
        final savedArea = find.byKey(const Key('replace-filter-active-area'));
        expect(
          find.descendant(
            of: savedArea,
            matching: find.text(
              AppL10n.of(tester.element(savedArea)).rx1AreaAbs,
            ),
          ),
          findsOneWidget,
        );
        await tap('replace-filter-reset');
        await tap('replace-filter-save');
        expect(find.byKey(const Key('replace-chip-area')), findsNothing);
        expect(unchanged(), isTrue);
        expect(h.editsStore.value, isEmpty);
        healthy();
        await tap('replace-filter');
        await tap('replace-filter-area-abs');
        await tap('replace-filter-cancel');
        expect(find.byKey(const Key('replace-chip-area')), findsNothing);
        healthy();
        await tap('replace-filter');
        await tap('replace-filter-area-abs');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('replace-filter')), findsOneWidget);
        expect(find.byKey(const Key('replace-chip-area')), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(Key('workout-edit-replace-$item')), findsOneWidget);
        expect(unchanged(), isTrue);
        expect(h.editsStore.value, isEmpty);
        healthy();
        await tap('workout-edit-replace-$item');
        await tap('replace-recommended-${Rx1Catalog.wallSit}');
        expect(
          unchanged(),
          isFalse,
          reason: 'only choosing a replacement writes it',
        );
        healthy();
        await tap('workout-edit-reset');
        expect(unchanged(), isTrue);
        healthy();
      });
    }
  }
}
