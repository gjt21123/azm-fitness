import 'dart:async';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/workout/presentation/next_workout_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_app_harness.dart';

void main() {
  for (final language in <String>['ar', 'en']) {
    testWidgets('p106 $language 24-hour accessibility and back dismissal', (
      tester,
    ) async {
      tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
      addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
      final semantics = tester.ensureSemantics();
      final h = ReminderAppHarness(locale: Locale(language));
      addTearDown(h.dispose);
      await h.pump(tester);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: true,
                textScaler: const TextScaler.linear(2),
              ),
              child: child!,
            ),
            home: const Scaffold(body: SizedBox()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).last);
      unawaited(showNextWorkoutSheet(context));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('next-workout-period')), findsNothing);
      expect(find.byKey(const Key('next-workout-hour')), findsOneWidget);
      expect(
        find.bySemanticsLabel(AppL10n.of(context).rp3bNextHour),
        findsOneWidget,
      );
      expect(
        tester.getSize(find.byKey(const Key('next-workout-info'))).shortestSide,
        greaterThanOrEqualTo(48),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(h.container.read(remindersControllerProvider).reminders, isEmpty);
      expect(find.byKey(const Key('next-workout-sheet')), findsNothing);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
    for (final dismiss in <bool>[false, true]) {
      testWidgets('p106 $language info and dismiss=$dismiss', (tester) async {
        final h = ReminderAppHarness(locale: Locale(language));
        addTearDown(h.dispose);
        await h.pump(tester);
        final context = tester.element(find.byType(Scaffold).last);
        final note = AppL10n.of(context).rp3bNextNote;
        unawaited(showNextWorkoutSheet(context));
        await tester.pumpAndSettle();
        expect(find.text(note), findsNothing);
        expect(
          tester
              .widget<AzmPrimaryButton>(
                find.byKey(const Key('next-workout-done')),
              )
              .solid,
          isTrue,
        );
        await tester.tap(find.byKey(const Key('next-workout-info')));
        await tester.pumpAndSettle();
        expect(find.text(note), findsOneWidget);
        await tester.tap(
          find.text(MaterialLocalizations.of(context).closeButtonLabel),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('next-workout-sheet')), findsOneWidget);
        expect(
          h.container.read(remindersControllerProvider).reminders,
          isEmpty,
        );
        await tester.tap(
          find.byKey(
            Key(dismiss ? 'next-workout-no-reminder' : 'next-workout-done'),
          ),
        );
        await tester.pumpAndSettle();
        final saved = h.container.read(remindersControllerProvider).reminders;
        if (dismiss) {
          expect(saved, isEmpty);
        } else {
          expect(saved.single.minuteOfDay, 21 * 60);
          expect(saved.single.weekdays, <int>[1, 2, 3, 4, 5, 6, 7]);
        }
        expect(find.byKey(const Key('next-workout-sheet')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
