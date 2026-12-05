import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/workout/presentation/next_workout_prompt.dart';
import 'package:azm_app/features/workout/presentation/workout_settings_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_app_harness.dart';

void main() {
  for (final language in <String>['ar', 'en']) {
    for (final twentyFour in <bool>[false, true]) {
      for (final width in <double>[425, 360]) {
        for (final scale in <double>[1, 2]) {
          testWidgets(
            'p106 clock $language 24h=$twentyFour width=$width text=$scale',
            (tester) async {
              await tester.binding.setSurfaceSize(Size(width, 400));
              addTearDown(() => tester.binding.setSurfaceSize(null));
              final h = ReminderAppHarness(locale: Locale(language));
              addTearDown(h.dispose);
              await h.pump(tester);
              final semantics = tester.ensureSemantics();
              await tester.pumpWidget(
                UncontrolledProviderScope(
                  container: h.container,
                  child: MaterialApp(
                    theme: AzmTheme.light(locale: Locale(language)),
                    locale: Locale(language),
                    localizationsDelegates: AppL10n.localizationsDelegates,
                    supportedLocales: AppL10n.supportedLocales,
                    builder: (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        size: Size(width, 400),
                        alwaysUse24HourFormat: twentyFour,
                        textScaler: TextScaler.linear(scale),
                      ),
                      child: child!,
                    ),
                    home: const Scaffold(body: SizedBox()),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              final context = tester.element(find.byType(Scaffold));
              final l10n = AppL10n.of(context);
              unawaited(showNextWorkoutSheet(context));
              await tester.pumpAndSettle();
              Finder wheel(String key) => find.byKey(Key('next-workout-$key'));
              final hour = tester.widget<WorkoutWheel>(wheel('hour'));
              expect(hour.visibleItems, 7);
              expect(hour.presentation, WorkoutWheelPresentation.clock);
              expect(hour.looping, isTrue);
              if (scale == 1) {
                expect(
                  hour.itemExtent,
                  closeTo(826 * 160 / 476 / 7 * width / 425, 0.01),
                );
                expect(hour.width, closeTo(40 * width / 425, 0.01));
              }
              expect(
                tester.getCenter(wheel('hour')).dx,
                lessThan(tester.getCenter(wheel('minute')).dx),
              );
              expect(
                wheel('period'),
                twentyFour ? findsNothing : findsOneWidget,
              );
              if (!twentyFour) {
                expect(
                  tester.getCenter(wheel('minute')).dx,
                  lessThan(tester.getCenter(wheel('period')).dx),
                );
              }
              final ruleBox = tester
                  .widgetList<Container>(
                    find.descendant(
                      of: wheel('hour'),
                      matching: find.byType(Container),
                    ),
                  )
                  .singleWhere((c) => c.decoration is BoxDecoration);
              final rules = ruleBox.decoration! as BoxDecoration;
              expect(rules.color, isNull);
              expect(rules.borderRadius, isNull);
              expect((rules.border! as Border).top.width, 0.7);
              expect(
                (rules.border! as Border).bottom.color,
                context.azmSurfaces.accent,
              );
              final hourText = tester
                  .widgetList<Text>(
                    find.descendant(
                      of: wheel('hour'),
                      matching: find.byType(Text),
                    ),
                  )
                  .first;
              expect(hourText.style?.fontSize, 18);
              expect(hourText.style?.fontWeight, FontWeight.w400);
              final minuteView = find.descendant(
                of: wheel('minute'),
                matching: find.byType(ListWheelScrollView),
              );
              // Drag to the previous minute across zero (00 -> 59), then use
              // the adjustable action to return to zero and back across it.
              await tester.ensureVisible(minuteView);
              await tester.pumpAndSettle();
              final gesture = await tester.startGesture(
                tester.getCenter(minuteView),
              );
              await gesture.moveBy(const Offset(0, 20));
              await tester.pump();
              await gesture.moveBy(Offset(0, hour.itemExtent));
              await gesture.up();
              await tester.pumpAndSettle();
              var minuteNode = tester.getSemantics(
                find.bySemanticsLabel(l10n.rp3bNextMinute),
              );
              expect(minuteNode.value, '59');
              minuteNode.owner!.performAction(
                minuteNode.id,
                SemanticsAction.increase,
              );
              await tester.pumpAndSettle();
              minuteNode = tester.getSemantics(
                find.bySemanticsLabel(l10n.rp3bNextMinute),
              );
              expect(minuteNode.value, '00');
              minuteNode.owner!.performAction(
                minuteNode.id,
                SemanticsAction.decrease,
              );
              await tester.pumpAndSettle();
              expect(
                tester
                    .getSemantics(find.bySemanticsLabel(l10n.rp3bNextMinute))
                    .value,
                '59',
              );
              final hourNode = tester.getSemantics(
                find.bySemanticsLabel(l10n.rp3bNextHour),
              );
              for (var step = 0; step < (twentyFour ? 3 : 1); step++) {
                hourNode.owner!.performAction(
                  hourNode.id,
                  twentyFour
                      ? SemanticsAction.increase
                      : SemanticsAction.decrease,
                );
                await tester.pumpAndSettle();
              }
              if (!twentyFour) {
                var periodNode = tester.getSemantics(
                  find.bySemanticsLabel(l10n.rp3bNextPeriod),
                );
                expect(periodNode.value, l10n.rp3bPm);
                periodNode.owner!.performAction(
                  periodNode.id,
                  SemanticsAction.decrease,
                );
                await tester.pumpAndSettle();
                periodNode = tester.getSemantics(
                  find.bySemanticsLabel(l10n.rp3bNextPeriod),
                );
                expect(periodNode.value, l10n.rp3bAm);
                periodNode.owner!.performAction(
                  periodNode.id,
                  SemanticsAction.increase,
                );
                await tester.pumpAndSettle();
              }
              final done = find.byKey(const Key('next-workout-done'));
              await tester.ensureVisible(done);
              await tester.tap(done);
              await tester.pumpAndSettle();
              final saved = h.container
                  .read(remindersControllerProvider)
                  .reminders
                  .single;
              expect(saved.minuteOfDay, twentyFour ? 59 : 20 * 60 + 59);
              expect(saved.weekdays, <int>[1, 2, 3, 4, 5, 6, 7]);
              expect(tester.takeException(), isNull);
              semantics.dispose();
            },
          );
        }
      }
    }
  }

  testWidgets(
    'default wheel retains DR1 band, text, geometry and finite edges',
    (tester) async {
      var changed = -1;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AzmTheme.light(locale: const Locale('en')),
          home: Scaffold(
            body: WorkoutWheel(
              values: const <int>[1, 2, 3],
              value: 1,
              labelOf: (v) => '$v',
              onChanged: (v) => changed = v,
              label: 'Default',
            ),
          ),
        ),
      );
      final wheel = tester.widget<WorkoutWheel>(find.byType(WorkoutWheel));
      expect(wheel.presentation, WorkoutWheelPresentation.band);
      expect(wheel.looping, isFalse);
      expect(wheel.visibleItems, 3);
      expect(wheel.itemExtent, 62);
      final view = tester.widget<ListWheelScrollView>(
        find.byType(ListWheelScrollView),
      );
      expect(view.diameterRatio, 3);
      expect(view.childDelegate, isA<ListWheelChildBuilderDelegate>());
      final band = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(WorkoutWheel),
              matching: find.byType(Container),
            ),
          )
          .singleWhere((c) => c.decoration is BoxDecoration);
      final decoration = band.decoration! as BoxDecoration;
      expect(
        decoration.color,
        tester.element(find.byType(WorkoutWheel)).azmSurfaces.surfaceMuted,
      );
      expect(decoration.border, isNull);
      expect(decoration.borderRadius, isNotNull);
      expect(tester.widget<Text>(find.text('1')).style?.fontSize, 24);
      expect(changed, -1);
      final node = tester.getSemantics(find.bySemanticsLabel('Default'));
      expect(
        node.getSemanticsData().hasAction(SemanticsAction.decrease),
        isFalse,
      );
      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pumpAndSettle();
      expect(changed, 2);
      semantics.dispose();
    },
  );
}
