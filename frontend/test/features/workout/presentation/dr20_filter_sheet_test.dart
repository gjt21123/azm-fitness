import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/features/workout/presentation/replace_exercise_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr20_filter_sheet.dart';
import '../../../support/workout_test_harness.dart';

void main() {
  for (final locale in AzmLocales.supported) {
    for (final large in <bool>[false, true]) {
      testWidgets(
        'p028 ${locale.languageCode} large=$large draft geometry and state',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final h = WorkoutHarness();
          addTearDown(h.dispose);
          await pumpDr20Filter(tester, h, locale, large: large);
          final scope = find.byType(ReplaceFilterSheet);
          expect(
            Directionality.of(tester.element(scope)),
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          final count = find.byKey(const Key('replace-filter-count'));
          final before = tester.widget<Text>(count).data;
          for (final field in ['area', 'difficulty', 'equipment']) {
            final chip = find.byKey(Key('replace-filter-active-$field'));
            final rect = tester.getRect(chip);
            expect(rect.height, greaterThanOrEqualTo(48));
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(large ? 320 : 425));
            expect(
              rect.top,
              greaterThanOrEqualTo(tester.getRect(count).bottom),
            );
          }
          final tileSemantics = find
              .descendant(
                of: find.byKey(const Key('replace-filter-area-shoulders')),
                matching: find.byType(Semantics),
              )
              .first;
          if (!large) {
            expect(
              tester.widget<Semantics>(tileSemantics).properties.selected,
              isTrue,
            );
          }
          final area = find.byKey(const Key('replace-filter-active-area'));
          final remove = find.byKey(
            const Key('replace-filter-active-area-remove'),
          );
          final data = tester.getSemantics(remove).getSemanticsData();
          expect(
            data.label,
            contains(locale.languageCode == 'ar' ? 'إزالة' : 'Remove'),
          );
          expect(data.hasAction(SemanticsAction.tap), isTrue);
          final labelText = tester
              .widget<Text>(
                find.byKey(const Key('replace-filter-active-area-label')),
              )
              .data!;
          expect(
            data.label,
            AppL10n.of(tester.element(scope)).rx1FilterRemove(labelText),
          );
          var buttons = 0;
          void countButtons(SemanticsNode node) {
            if (node.getSemanticsData().flagsCollection.isButton) {
              buttons++;
            }
            node.visitChildren((child) {
              countButtons(child);
              return true;
            });
          }

          countButtons(tester.getSemantics(area));
          expect(buttons, 1, reason: 'one removal button per p028 chip');

          final topBefore = tester
              .getTopLeft(find.byKey(const Key('replace-filter-sheet')))
              .dy;
          final label = find.byKey(
            const Key('replace-filter-active-area-label'),
          );
          await tester.ensureVisible(label);
          await tester.tap(label);
          await tester.pumpAndSettle();
          expect(tester.widget<Text>(count).data, before);
          expect(area, findsOneWidget);
          final x = tester.getRect(remove);
          expect(x.width, greaterThanOrEqualTo(48));
          expect(x.height, greaterThanOrEqualTo(48));
          expect(
            x.overlaps(tester.getRect(label)),
            isFalse,
            reason: 'text and X are disjoint hit regions',
          );
          expect(
            x.center.dx < tester.getCenter(label).dx,
            locale.languageCode == 'ar',
          );
          await tester.tap(remove);
          await tester.pumpAndSettle();
          expect(area, findsNothing);
          if (!large) {
            expect(
              tester.widget<Semantics>(tileSemantics).properties.selected,
              isFalse,
            );
          }
          expect(tester.widget<Text>(count).data, isNot(before));
          expect(
            find.byKey(const Key('replace-filter-active-difficulty')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('replace-filter-active-equipment')),
            findsOneWidget,
          );
          final topAfter = tester
              .getTopLeft(find.byKey(const Key('replace-filter-sheet')))
              .dy;
          // Geometry is evidence, independent of platform-specific PNG rasterization.
          debugPrint(
            'DR20 ${locale.languageCode} large=$large listTop $topBefore -> $topAfter; count $before -> ${tester.widget<Text>(count).data}',
          );
          for (final field in ['difficulty', 'equipment']) {
            final remove = find.byKey(
              Key('replace-filter-active-$field-remove'),
            );
            await tester.ensureVisible(remove);
            await tester.tap(remove);
            await tester.pumpAndSettle();
          }
          expect(find.byKey(const Key('replace-filter-active')), findsNothing);
          expect(
            tester
                .widget<IconButton>(
                  find.byKey(const Key('replace-filter-reset')),
                )
                .onPressed,
            isNull,
          );
          expect(tester.takeException(), isNull);
          semantics.dispose();
        },
      );
    }
  }
}
