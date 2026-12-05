import 'dart:ui' show SemanticsAction;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/rx1_catalog.dart';
import '../../../support/workout_test_harness.dart';

/// RX1 (1.8.0 `p026`–`p028`): the edit page's ⇄ opens the replace sheet;
/// "Recommended" (similar, harder), the filter sheet, the search, the
/// planned exercise put back, the loading/empty/error states, the choice on
/// the edit page, the preview and the player, Reset, and SF2c's one choice
/// per item. Through the real router on the contract mocks, with a CNT1-like
/// catalog.
void main() {
  late WorkoutHarness h;

  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const squatRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01';
  const pushUpRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02';

  Override catalog({bool fail = false}) =>
      replaceCatalogProvider.overrideWith((ref, locale) async {
        if (fail) throw StateError('offline');
        return Rx1Catalog.rows(arabic: locale == 'ar');
      });

  setUp(() => h = WorkoutHarness(overrides: <Override>[catalog()]));
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Taps [key] in the filter sheet's list, scrolled into view from its top.
  Future<void> tapInFilter(WidgetTester tester, String key) async {
    final list = find.byKey(const Key('replace-filter-sheet'));
    await tester.drag(list, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      100,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> openEdit(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale);
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tap(tester, 'workout-preview-edit');
  }

  Map<String, String> stored() => <String, String>{
    for (final scope in h.replacementsStore.value.values)
      for (final entry in scope.entries) entry.key: entry.value.id,
  };

  testWidgets('⇄ opens the sheet: current, filter on the area, recommended '
      'similar and harder, all; a choice replaces the item everywhere', (
    tester,
  ) async {
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    expect(find.byKey(const Key('replace-sheet')), findsOneWidget);
    expect(find.text('Current: Bodyweight Squat'), findsOneWidget);
    expect(find.text('Replace with…'), findsOneWidget);
    expect(find.text('Filtered (4)'), findsOneWidget);
    expect(find.byKey(const Key('replace-chip-area')), findsOneWidget);
    expect(find.text('Legs'), findsOneWidget);
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('Similar'), findsNWidgets(2));
    expect(find.text('Harder'), findsOneWidget);
    expect(
      find.byKey(const Key('replace-recommended-${Rx1Catalog.gobletSquat}')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('All'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('replace-sheet')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('All'), findsOneWidget);
    expect(
      find.byKey(Key('replace-all-$squatRelease')),
      findsNothing,
      reason: 'the current exercise is not a choice',
    );

    await tap(tester, 'replace-recommended-${Rx1Catalog.wallSit}');
    expect(find.byKey(const Key('replace-sheet')), findsNothing);
    expect(stored(), <String, String>{warmUpItem: Rx1Catalog.wallSit});
    expect(find.text('Wall Sit'), findsOneWidget);
    expect(
      find.byKey(const Key('workout-edit-replaced-$warmUpItem')),
      findsOneWidget,
    );
    expect(find.text('Replaced · instead of Bodyweight squat'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('workout-preview-replaced-$warmUpItem')),
      findsOneWidget,
    );
    expect(find.text('Wall Sit'), findsOneWidget);

    await tap(tester, 'workout-start');
    expect(h.workout!.currentExercise!.displayName, 'Wall sit');
    expect(h.workout!.currentExercise!.exerciseReleaseId, squatRelease);
    await h.settle();
    h.dispose();
  });

  testWidgets('the filter sheet counts as it changes; Save applies; chips '
      'remove one filter; Clear removes all', (tester) async {
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await tap(tester, 'replace-filter');
    expect(find.byKey(const Key('replace-filter-sheet')), findsOneWidget);
    expect(find.text('4 exercises'), findsOneWidget);
    await tapInFilter(tester, 'replace-filter-difficulty-intermediate');
    expect(find.text('1 exercise'), findsOneWidget);
    await tap(tester, 'replace-filter-cancel');
    expect(find.text('Filtered (4)'), findsOneWidget, reason: 'unchanged');

    await tap(tester, 'replace-filter');
    await tapInFilter(tester, 'replace-filter-difficulty-intermediate');
    await tap(tester, 'replace-filter-save');
    expect(find.text('Filtered (1)'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove the filter Legs'));
    await tester.pumpAndSettle();
    expect(find.text('Filtered (2)'), findsOneWidget, reason: 'all medium');

    await tap(tester, 'replace-filter');
    await tapInFilter(tester, 'replace-filter-equipment-none');
    expect(find.text('1 exercise'), findsOneWidget);
    await tap(tester, 'replace-filter-reset');
    expect(find.text('9 exercises'), findsOneWidget);
    await tapInFilter(tester, 'replace-filter-area-abs');
    await tap(tester, 'replace-filter-save');
    expect(find.text('Filtered (1)'), findsOneWidget);
    expect(find.byKey(Key('replace-all-${Rx1Catalog.plank}')), findsOneWidget);

    await tap(tester, 'replace-clear');
    expect(find.text('Filter'), findsOneWidget);
    expect(find.byKey(const Key('replace-chip-area')), findsNothing);
    h.dispose();
  });

  for (final locale in AzmLocales.supported) {
    for (final large in <bool>[false]) {
      testWidgets('draft chips ${locale.languageCode} large=$large: remove, '
          'cancel, Back and Save never replace an exercise', (tester) async {
        tester.view.physicalSize = Size(large ? 960 : 1275, 2760);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openEdit(tester, locale: locale);
        await tap(tester, 'workout-edit-replace-$warmUpItem');
        await tap(tester, 'replace-filter');
        final area = find.byKey(const Key('replace-filter-active-area'));
        expect(area, findsOneWidget);
        final initialChip = tester.getRect(area);
        final initialListTop = tester
            .getTopLeft(find.byKey(const Key('replace-filter-sheet')))
            .dy;
        expect(tester.getSize(area).height, greaterThanOrEqualTo(48));
        await tapInFilter(tester, 'replace-filter-difficulty-intermediate');
        await tapInFilter(tester, 'replace-filter-equipment-none');
        expect(
          find.byKey(const Key('replace-filter-active-difficulty')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('replace-filter-active-equipment')),
          findsOneWidget,
        );
        final count = find.byKey(const Key('replace-filter-count'));
        final before = tester.widget<Text>(count).data;
        await tap(tester, 'replace-filter-active-difficulty-remove');
        expect(tester.widget<Text>(count).data, isNot(before));
        expect(
          find.byKey(const Key('replace-filter-active-difficulty')),
          findsNothing,
        );
        await tap(tester, 'replace-filter-active-equipment-remove');
        await tap(tester, 'replace-filter-active-area-remove');
        expect(find.byKey(const Key('replace-filter-active')), findsNothing);
        debugPrint(
          'DR20 real ${locale.languageCode}: chip=$initialChip listTop=$initialListTop -> ${tester.getTopLeft(find.byKey(const Key("replace-filter-sheet"))).dy}',
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('replace-filter-reset')))
              .onPressed,
          isNull,
        );
        await tapInFilter(tester, 'replace-filter-difficulty-intermediate');
        expect(
          tester
              .widget<ChoiceChip>(
                find.byKey(const Key('replace-filter-difficulty-intermediate')),
              )
              .selected,
          isTrue,
        );
        await tap(tester, 'replace-filter-active-difficulty-remove');
        expect(
          tester
              .widget<ChoiceChip>(
                find.byKey(const Key('replace-filter-difficulty-intermediate')),
              )
              .selected,
          isFalse,
        );
        await tap(tester, 'replace-filter-cancel');
        expect(find.byKey(const Key('replace-chip-area')), findsOneWidget);
        await tap(tester, 'replace-filter');
        expect(area, findsOneWidget);
        await tap(tester, 'replace-filter-active-area-remove');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(tester, 'replace-filter');
        expect(area, findsOneWidget, reason: 'Back discards draft removal');
        await tap(tester, 'replace-filter-active-area-remove');
        await tap(tester, 'replace-filter-save');
        expect(find.byKey(const Key('replace-chip-area')), findsNothing);
        expect(stored(), isEmpty, reason: 'filters never choose an exercise');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('search narrows the list; nothing found is the empty state', (
    tester,
  ) async {
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await tap(tester, 'replace-clear');
    await tester.enterText(find.byKey(const Key('replace-search')), 'PUSH');
    await tester.pumpAndSettle();
    expect(find.text('Recommended'), findsNothing);
    expect(find.byKey(Key('replace-all-$pushUpRelease')), findsOneWidget);
    expect(
      find.byKey(Key('replace-all-${Rx1Catalog.declinePushUp}')),
      findsOneWidget,
    );
    expect(find.byKey(Key('replace-all-${Rx1Catalog.wallSit}')), findsNothing);
    await tester.enterText(find.byKey(const Key('replace-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('replace-empty')), findsOneWidget);
    expect(
      find.text('No exercise matches. Try another word or clear the filter.'),
      findsOneWidget,
    );
    await tap(tester, 'replace-search-clear');
    expect(find.text('Recommended'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a replaced item offers its planned exercise back; Reset '
      'drops the replacement', (tester) async {
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await tap(tester, 'replace-recommended-${Rx1Catalog.lunge}');
    expect(stored(), <String, String>{warmUpItem: Rx1Catalog.lunge});

    await tap(tester, 'workout-edit-replace-$warmUpItem');
    expect(find.text('Current: Forward Lunge'), findsOneWidget);
    expect(find.text('Planned'), findsOneWidget);
    await tap(tester, 'replace-planned-$squatRelease');
    expect(stored(), isEmpty);
    expect(
      find.byKey(const Key('workout-edit-replaced-$warmUpItem')),
      findsNothing,
    );

    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await tap(tester, 'replace-recommended-${Rx1Catalog.wallSit}');
    expect(stored(), isNotEmpty);
    await tap(tester, 'workout-edit-reset');
    expect(stored(), isEmpty);
    h.dispose();
  });

  testWidgets('one choice per item: a named alternative (SF2c) drops the '
      'replacement', (tester) async {
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await tap(tester, 'replace-recommended-${Rx1Catalog.wallSit}');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // PF1: the preview's ⇄ opens the same sheet; the push-up is one of the
    // squat's named alternatives, so it stays an SF2c substitution.
    await tap(tester, 'workout-preview-substitute-$warmUpItem');
    await tap(tester, 'replace-clear');
    await tester.enterText(find.byKey(const Key('replace-search')), 'push');
    await tester.pumpAndSettle();
    await tap(tester, 'replace-all-$pushUpRelease');
    expect(stored(), isEmpty);
    expect(
      find.byKey(const Key('workout-preview-substituted-$warmUpItem')),
      findsOneWidget,
    );
    h.dispose();
  });

  testWidgets('the catalog not loading shows the error with a retry', (
    tester,
  ) async {
    h.dispose();
    h = WorkoutHarness(overrides: <Override>[catalog(fail: true)]);
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    expect(find.byKey(const Key('replace-error')), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, 'replace-close');
    expect(find.byKey(const Key('replace-sheet')), findsNothing);
    expect(stored(), isEmpty);
    h.dispose();
  });

  testWidgets('Arabic: the sheet mirrors and speaks Arabic', (tester) async {
    await openEdit(tester, locale: AzmLocales.arabic);
    final replace = tester.getCenter(
      find.byKey(const Key('workout-edit-replace-$warmUpItem')),
    );
    expect(replace.dx, lessThan(200), reason: 'the end side is the left');
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    expect(find.text('الاستبدال بـ…'), findsOneWidget);
    expect(find.text('مستحسن'), findsOneWidget);
    expect(find.text('مماثل'), findsNWidgets(2));
    expect(find.text('أصعب'), findsOneWidget);
    expect(find.text('الساقين'), findsOneWidget);
    final close = tester.getCenter(find.byKey(const Key('replace-close')));
    expect(close.dx, lessThan(200));
    final filter = tester.getCenter(find.byKey(const Key('replace-filter')));
    expect(filter.dx, greaterThan(200), reason: 'the start side is the right');
    h.dispose();
  });

  for (final locale in AzmLocales.supported) {
    testWidgets(
      'p027 applied action ${locale.languageCode}: label, removal and rows',
      (tester) async {
        const large = bool.fromEnvironment('P027_LARGE_ROUTE');
        tester.view.physicalSize = large
            ? const Size(960, 1704)
            : const Size(1275, 2760);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = large ? 2 : 1;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        h.dispose();
        h = WorkoutHarness(
          overrides: [
            catalog(),
            catalogReferenceLabelsProvider.overrideWith(
              (ref, code) => CatalogReferenceLabels(
                muscles: const {},
                equipment: {
                  'dumbbells': code == 'ar'
                      ? 'مجموعة الأثقال اليدوية القابلة للتعديل'
                      : 'Adjustable hand weights with removable plates',
                },
              ),
            ),
          ],
        );
        final semantics = tester.ensureSemantics();
        try {
          await openEdit(tester, locale: locale);
          await tap(tester, 'workout-edit-replace-$warmUpItem');
          await tap(tester, 'replace-filter');
          await tapInFilter(tester, 'replace-filter-difficulty-intermediate');
          await tapInFilter(tester, 'replace-filter-equipment-dumbbells');
          await tap(tester, 'replace-filter-save');

          final sheet = find.byKey(const Key('replace-sheet'));
          final scroll = find
              .descendant(of: sheet, matching: find.byType(Scrollable))
              .first;
          Future<void> reveal(Finder target) async {
            if (target.evaluate().isEmpty) {
              await tester.scrollUntilVisible(target, 80, scrollable: scroll);
            }
            await Scrollable.ensureVisible(
              tester.element(target),
              alignment: .5,
            );
            await tester.pumpAndSettle();
          }

          Future<Set<String>> results() async {
            final position = tester
                .state<ScrollableState>(
                  find
                      .descendant(of: sheet, matching: find.byType(Scrollable))
                      .first,
                )
                .position;
            final rows = <String>{};
            position.jumpTo(0);
            await tester.pumpAndSettle();
            while (true) {
              for (final element
                  in find
                      .byWidgetPredicate(
                        (widget) =>
                            widget.key is ValueKey<String> &&
                            (widget.key! as ValueKey<String>).value.startsWith(
                              'replace-all-',
                            ),
                      )
                      .evaluate()) {
                rows.add((element.widget.key! as ValueKey<String>).value);
              }
              if (position.extentAfter < 1) break;
              position.jumpTo(
                (position.pixels + position.viewportDimension * .8).clamp(
                  0,
                  position.maxScrollExtent,
                ),
              );
              await tester.pumpAndSettle();
            }
            position.jumpTo(0);
            await tester.pumpAndSettle();
            return rows;
          }

          final keys = ['area', 'difficulty', 'equipment'];
          Finder chip(String key) => find.byKey(Key('replace-chip-$key'));
          final before = await results();
          expect(before, contains('replace-all-${Rx1Catalog.gobletSquat}'));
          for (final key in keys) {
            final text = find.descendant(
              of: chip(key),
              matching: find.byType(Text),
            );
            await reveal(text);
            final paragraph = tester.renderObject<RenderParagraph>(text);
            final label = tester.widget<Text>(text).data!;
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: label.length),
            );
            if (large && key == 'equipment') {
              expect(boxes.map((b) => b.top).toSet().length, greaterThan(1));
              expect(paragraph.didExceedMaxLines, isFalse);
            }
            await tester.tapAt(
              paragraph.localToGlobal(boxes.first.toRect().center),
            );
            await tester.pumpAndSettle();
            expect(
              chip(key),
              findsOneWidget,
              reason: 'p027 applied label is inert',
            );
            expect(await results(), before);
          }
          final remaining = keys.toSet();
          var prior = before;
          for (final key in keys) {
            final root = chip(key);
            final text = find.descendant(of: root, matching: find.byType(Text));
            final remove = find.descendant(
              of: root,
              matching: find.byType(IconButton),
            );
            await reveal(remove);
            final label = tester.widget<Text>(text).data!;
            final name = AppL10n.of(tester.element(root))
                .rx1FilterRemove(label);
            expect(find.bySemanticsLabel(name), findsOneWidget);
            final node = tester.getSemantics(remove);
            expect(
              node.getSemanticsData().hasAction(SemanticsAction.tap),
              isTrue,
            );
            expect(node.flagsCollection.isButton, isTrue);
            expect(
              node.getSemanticsData().hasAction(SemanticsAction.focus),
              isTrue,
            );
            expect(node.label, name);
            expect(tester.getSize(remove), const Size(48, 48));
            final rect = tester.getRect(remove);
            final labelRect = tester.getRect(text);
            expect(rect.overlaps(labelRect), isFalse);
            expect(
              rect.center.dx > labelRect.center.dx,
              locale.languageCode == 'en',
            );
            expect(
              tester
                  .getSemantics(text)
                  .getSemanticsData()
                  .hasAction(SemanticsAction.tap),
              isFalse,
            );
            final glyph = find.descendant(
              of: remove,
              matching: find.byIcon(Icons.cancel),
            );
            await tester.tapAt(tester.getCenter(glyph));
            await tester.pumpAndSettle();
            remaining.remove(key);
            for (final entry in keys) {
              expect(
                chip(entry),
                remaining.contains(entry) ? findsOneWidget : findsNothing,
              );
            }
            final next = await results();
            expect(next, containsAll(prior));
            prior = next;
            expect(stored(), isEmpty);
            expect(h.editsStore.value, isEmpty);
          }
          expect(prior.length, greaterThan(before.length));
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      },
    );
  }

  testWidgets('every control is a 48 dp target with a label', (tester) async {
    final semantics = tester.ensureSemantics();
    await openEdit(tester);
    await tap(tester, 'workout-edit-replace-$warmUpItem');
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
    h.dispose();
  });
}
