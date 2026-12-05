import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../support/rx1_catalog.dart';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr20_filter_sheet.dart';
import '../../../support/golden_harness.dart';
import '../../../support/workout_test_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final locale in AzmLocales.supported) {
    testWidgets('R1 real edit route ${locale.languageCode} 425/100%', (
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
      tester.view.physicalSize = const Size(1275, 2760);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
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
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap('workout-preview-edit');
      await tap('workout-edit-replace-c1000000-0000-4000-8000-000000000041');
      await tap('replace-filter');
      final count = find.byKey(const Key('replace-filter-count'));
      final before = tester.widget<Text>(count).data;
      final label = find.byKey(const Key('replace-filter-active-area-label'));
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(count).data, before);
      final x = find.byKey(const Key('replace-filter-active-area-remove'));
      expect(tester.getSize(x), const Size(48, 48));
      for (final action in ['cancel', 'save']) {
        final rect = tester.getRect(find.byKey(Key('replace-filter-$action')));
        expect(rect.size, const Size(192.5, 55));
        expect(rect.bottom, 904);
        debugPrint(
          'R1 real ${locale.languageCode} 425 $action=$rect X=${tester.getRect(x)} count=${tester.getRect(count)}',
        );
      }
      await tap('replace-filter-active-area-remove');
      expect(tester.widget<Text>(count).data, isNot(before));
      await tap('replace-filter-cancel');
      expect(find.byKey(const Key('replace-chip-area')), findsOneWidget);
      await tap('replace-filter');
      await tap('replace-filter-active-area-remove');
      await tap('replace-filter-save');
      expect(find.byKey(const Key('replace-chip-area')), findsNothing);
      expect(
        h.replacementsStore.value.values.every((entries) => entries.isEmpty),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
    for (final large in [false, true]) {
      testWidgets('R1 words ${locale.languageCode} large=$large', (
        tester,
      ) async {
        final h = WorkoutHarness();
        addTearDown(h.dispose);
        await pumpDr20Filter(tester, h, locale, large: large);
        final splitWords = <String>[];
        for (final key in [
          'replace-filter-cancel',
          'replace-filter-save',
          'replace-filter-count',
        ]) {
          final finder = find.byKey(Key(key));
          final rich = find
              .descendant(of: finder, matching: find.byType(RichText))
              .first;
          final paragraph = tester.renderObject<RenderParagraph>(rich);
          final text = paragraph.text.toPlainText();
          for (final word in RegExp(r'\S+').allMatches(text)) {
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: word.start, extentOffset: word.end),
            );
            final lines = boxes.map((box) => (box.top * 100).round()).toSet();
            if (lines.length != 1) {
              splitWords.add('$key splits ${word.group(0)}: $boxes');
            }
          }
          expect(paragraph.didExceedMaxLines, isFalse);
          debugPrint(
            'R1 ${locale.languageCode} large=$large $key target=${tester.getRect(finder)} text=${paragraph.size} "$text"',
          );
        }
        expect(splitWords, isEmpty, reason: splitWords.join('\n'));
        final list = find.byKey(const Key('replace-filter-sheet'));
        expect(tester.getSize(list).height, greaterThanOrEqualTo(48));
        final equipment = find.byKey(
          const Key('replace-filter-equipment-none'),
        );
        await tester.scrollUntilVisible(
          equipment,
          100,
          scrollable: find
              .descendant(of: list, matching: find.byType(Scrollable))
              .first,
        );
        await Scrollable.ensureVisible(
          tester.element(equipment),
          alignment: 0.5,
        );
        await tester.tap(equipment);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('replace-filter-active-equipment')),
          findsNothing,
        );

        expect(tester.takeException(), isNull);
      });
    }
  }
}
