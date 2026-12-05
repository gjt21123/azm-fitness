import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/reminder_app_harness.dart';
import '../support/reminder_test_support.dart';
import '../support/workout_test_harness.dart';

/// QA2: the S20 guidelines (tap targets, labelled tap targets, text contrast)
/// on the W14f screens no earlier accessibility test opened: the reminders
/// list, editor and explanation (SR6), account deletion (SB2), the paywall
/// sheet (SP1), the plan, adjust-plan choice and preview (FB2b, RP2) and the summary
/// with the "how did it feel" card (FB2a), in both locales and in Arabic at
/// 200 % text.
void main() {
  Future<void> meetsAll(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  // Both locales at 100 %, and Arabic at 200 %: a RenderFlex overflow there
  // fails the test as clipped Arabic.
  for (final (locale, scale) in <(Locale, double)>[
    (AzmLocales.arabic, 1.0),
    (AzmLocales.english, 1.0),
    (AzmLocales.arabic, 2.0),
  ]) {
    final label = '${locale.languageCode} ${(scale * 100).round()} %';

    group('reminders ($label)', () {
      const remindersPath = AzmRoutes.remindersFullPath;
      const explainPath = '$remindersPath/${AzmRoutes.reminderExplainPath}';
      const editPath = '$remindersPath/${AzmRoutes.reminderEditPath}';
      const deletePath =
          '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
          '/${AzmRoutes.profileAccountDeletePath}';

      // Each location with a key that proves the screen, not a redirect,
      // is what the guidelines ran on.
      for (final (location, shown) in <(String, String)>[
        (remindersPath, 'reminder-row-r1'),
        (explainPath, 'reminder-explain-preview'),
        (editPath, 'reminder-editor-time'),
        (deletePath, 'account-deletion-form'),
      ]) {
        testWidgets('$location meets the guidelines', (tester) async {
          final handle = tester.ensureSemantics();
          final h = ReminderAppHarness(
            locale: locale,
            store: InMemoryReminderStore(
              storedReminders(<Reminder>[
                Reminder(id: 'r1', minuteOfDay: 18 * 60, weekdays: <int>[3]),
              ]),
            ),
          );
          addTearDown(h.dispose);
          await h.pump(tester, location: location, textScale: scale);
          expect(find.byKey(Key(shown)), findsOneWidget);
          await meetsAll(tester);
          handle.dispose();
        });
      }
    });

    group('workout and plan ($label)', () {
      late WorkoutHarness h;

      setUp(() => h = WorkoutHarness());
      tearDown(() => h.dispose());

      Future<void> pumpApp(WidgetTester tester) async {
        h.container.read(localeControllerProvider.notifier).select(locale);
        await h.container.read(sessionControllerProvider.notifier).signIn();
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: UncontrolledProviderScope(
              container: h.container,
              child: const AzmApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> go(WidgetTester tester, String location) async {
        h.container.read(routerProvider).go(location);
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(WidgetTester tester, String key) async {
        final finder = find.byKey(Key(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      testWidgets('the paywall sheet meets the guidelines', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpApp(tester);
        await go(
          tester,
          programDetailLocation(MockBackend.gatedProgramReleaseId),
        );
        await tapKey(tester, 'program-paywall');
        expect(find.byKey(const Key('paywall')), findsOneWidget);
        await meetsAll(tester);
        handle.dispose();
      });

      testWidgets('the adjust-plan sheet and preview meet the guidelines', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await h.enroll();
        await pumpApp(tester);
        await go(
          tester,
          programScheduleLocation(MockBackend.knownProgramReleaseId),
        );
        // RP2b: the 28-day plan (p040), the level picker opened from the
        // level under the title (p141) and the before/after preview (d107).
        await meetsAll(tester);
        // CL1b: the relative adjustment opens from the ⋮ menu.
        await tester.tap(find.byKey(const Key('schedule-plan-controls')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('adjust-plan-entry')));
        await tester.pumpAndSettle();
        await meetsAll(tester);
        // At 200 % the lower rows sit below the sheet's fold.
        await tester.scrollUntilVisible(
          find.byKey(const Key('adjust-option-1')),
          100,
          scrollable: find.descendant(
            of: find.byKey(const Key('adjust-plan-sheet')),
            matching: find.byType(Scrollable),
          ),
        );
        await tapKey(tester, 'adjust-option-1');
        await tapKey(tester, 'adjust-done');
        expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
        await meetsAll(tester);
        handle.dispose();
      });

      testWidgets('the summary with the feel card meets the guidelines', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await h.enroll();
        await pumpApp(tester);
        await go(tester, workoutPreviewLocation(Fixture.dayOne));
        await tapKey(tester, 'workout-start');
        for (var i = 0; i < 60; i++) {
          h.clock.advance(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pumpAndSettle();
        final feel = find.byKey(const Key('feedback-feel-too_easy'));
        await tester.scrollUntilVisible(
          feel,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('workout-summary')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('workout-summary')), findsOneWidget);
        await meetsAll(tester);
        handle.dispose();
      });
    });
  }

  // UX2 (QA2-F08): account deletion in dark, both locales: the danger card's
  // text on the navy card must keep its contrast.
  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    testWidgets('account deletion in dark meets the guidelines '
        '(${locale.languageCode})', (tester) async {
      final handle = tester.ensureSemantics();
      final h = ReminderAppHarness(locale: locale);
      addTearDown(h.dispose);
      await h.container
          .read(themeModeControllerProvider.notifier)
          .select(ThemeMode.dark);
      await h.pump(
        tester,
        location:
            '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
            '/${AzmRoutes.profileAccountDeletePath}',
      );
      expect(find.byKey(const Key('account-deletion-form')), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
        Brightness.dark,
      );
      await meetsAll(tester);
      await tester.tap(find.byKey(const Key('account-deletion-confirm')));
      await tester.pumpAndSettle();
      await meetsAll(tester);
      handle.dispose();
    });
  }
}
