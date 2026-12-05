import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/plan_adjustment.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RFC-0004 §D.3 on the schedule, on mocks: the current level under the
/// plan's title (RP2b, 1.8.0 `p141`), the level picker and its five levels,
/// the before/after preview, Apply with the snackbar and Undo, "Undo last
/// change" in the ⋮ menu, and every preview/apply state.
void main() {
  late WorkoutHarness h;
  late String enrollmentId;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpSchedule(WidgetTester tester, {Locale? locale}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    if (locale != null) {
      h.container.read(localeControllerProvider.notifier).select(locale);
    }
    enrollmentId = (await h.enroll()).enrollmentId;
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
  }

  /// RP2: the adjust entries live in the plan's ⋮ menu (d102).
  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
  }

  Future<void> closeMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('schedule-controls-close')));
    await tester.pumpAndSettle();
  }

  /// CL1b (PAR1-Q4): the relative level is named in the ⋮ menu's
  /// "Adjust difficulty (level)" entry; the title shows the absolute level.
  Future<void> expectLevel(WidgetTester tester, String name) async {
    await openMenu(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('adjust-plan-current'))).data,
      contains(name),
    );
    await closeMenu(tester);
  }

  /// CL1b: the adjust entry is in the ⋮ menu.
  Future<void> tapAdjustEntry(WidgetTester tester) async {
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('adjust-plan-entry')));
    await tester.pumpAndSettle();
  }

  /// The level under the title, the level row of the picker (p141) and
  /// Done.
  Future<void> openOption(WidgetTester tester, String key) async {
    await tapAdjustEntry(tester);
    // At 200 % the lower rows may be below the sheet's fold.
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      100,
      scrollable: find.descendant(
        of: find.byKey(const Key('adjust-plan-sheet')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-done')));
    await tester.pumpAndSettle();
  }

  Future<void> setLevel(int level) => h.backend.adjustProgramDifficulty(
    clientAdjustmentId: 'seed-$level',
    enrollmentId: enrollmentId,
    level: level,
    source: AdjustmentSource.userChoice,
  );

  testWidgets('English: entry, sheet, preview, Apply, snackbar Undo', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await expectLevel(tester, 'As designed');
    await openMenu(tester);
    expect(
      find.text('Adjust plan difficulty\nCurrent: As designed'),
      findsOneWidget,
    );
    expect(find.text('Adjust plan difficulty'), findsNothing);
    expect(find.byKey(const Key('adjust-plan-undo-last')), findsNothing);
    await closeMenu(tester);

    await tapAdjustEntry(tester);
    final sheet = find.byKey(const Key('adjust-plan-sheet'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Choose the challenge level'),
      ),
      findsOneWidget,
    );
    // RP2b (p141): the five levels, easiest first, the current one
    // selected.
    final rows = <String>[
      'Much easier',
      'A little easier',
      'As designed',
      'A little harder',
      'Much harder',
    ];
    for (final (index, label) in rows.indexed) {
      final row = find.descendant(of: sheet, matching: find.text(label));
      expect(row, findsOneWidget);
      if (index > 0) {
        final previous = find.descendant(
          of: sheet,
          matching: find.text(rows[index - 1]),
        );
        expect(
          tester.getCenter(row).dy,
          greaterThan(tester.getCenter(previous).dy),
        );
      }
    }
    expect(
      tester.getSemantics(find.byKey(const Key('adjust-option-0'))),
      isSemantics(isSelected: true, isButton: true),
    );
    // At level 0 there is no separate "back to the original plan".
    expect(find.byKey(const Key('adjust-option-original')), findsNothing);
    await tester.tap(find.byKey(const Key('adjust-option-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-done')));
    await tester.pumpAndSettle();

    expect(find.text('Preview: A little harder'), findsOneWidget);
    // Day 1 (warm-up only) and day 2 are both still to do.
    expect(
      find.text('Applies to your 2 remaining training days'),
      findsOneWidget,
    );
    expect(find.text('Warm-up and cool-down stay the same.'), findsOneWidget);
    expect(
      find.text("Workouts you've completed don't change."),
      findsOneWidget,
    );
    // Release two at +1: straight 8–12 → 10–14, circuit 10 → 12 reps and
    // 30 → 33 s; the warm-up and cool-down rows are not listed.
    expect(find.text('8–12 reps × 2'), findsOneWidget);
    expect(find.text('10–14 reps × 2'), findsOneWidget);
    expect(find.text('10 reps × 1'), findsOneWidget);
    expect(find.text('12 reps × 1'), findsOneWidget);
    expect(find.text('30 s × 1'), findsOneWidget);
    expect(find.text('33 s × 1'), findsOneWidget);
    expect(find.text('60 s × 1'), findsNothing);
    // Each row is one semantics node.
    final row = find.byKey(
      const Key('adjust-row-c1000000-0000-4000-8000-000000000042'),
    );
    expect(
      tester.getSemantics(row).label,
      endsWith(', now 8–12 reps × 2, after 10–14 reps × 2'),
    );

    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    final call = h.backend.adjustmentCalls.single;
    expect(call['p_level'], 1);
    expect(call['p_source'], 'user_choice');
    expect(call['p_enrollment_id'], enrollmentId);
    expect(find.text('Your plan was updated'), findsOneWidget);
    await expectLevel(tester, 'A little harder');
    await openMenu(tester);
    expect(find.byKey(const Key('adjust-plan-undo-last')), findsOneWidget);
    await closeMenu(tester);

    await tester.tap(find.byKey(const Key('adjust-plan-snackbar-undo')));
    await tester.pumpAndSettle();
    expect(h.backend.adjustmentCalls, hasLength(2));
    expect(h.backend.adjustmentCalls.last['p_level'], 0);
    expect(h.backend.adjustmentCalls.last['p_source'], 'undo');
    await expectLevel(tester, 'As designed');
    await openMenu(tester);
    // The newest row is an undo: nothing left to undo (Q-9).
    expect(find.byKey(const Key('adjust-plan-undo-last')), findsNothing);
    await closeMenu(tester);
  });

  testWidgets('Arabic RTL: the entry and the preview are localized', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.arabic);
    await expectLevel(tester, 'كما صُممت');
    await openMenu(tester);
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('adjust-plan-current'))),
      ),
      TextDirection.rtl,
    );
    await tester.tap(find.byKey(const Key('adjust-plan-entry')));
    await tester.pumpAndSettle();
    expect(find.text('اختر مستوى التحدي'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await openOption(tester, 'adjust-option--1');
    expect(find.text('معاينة: أسهل قليلاً'), findsOneWidget);
    expect(find.text('ينطبق على يومَي تدريب متبقيين'), findsOneWidget);
    expect(find.text('الإحماء والتهدئة لا تتغير.'), findsOneWidget);
    expect(find.text('تطبيق'), findsOneWidget);
  });

  testWidgets('at +2 the picker offers no harder step, and '
      '"Back to the original plan" sets 0', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await setLevel(2);
    h.container.invalidate(currentAdjustmentProvider(enrollmentId));
    await tester.pumpAndSettle();
    await expectLevel(tester, 'Much harder');
    await tapAdjustEntry(tester);
    // RP2b: the picker lists only the five valid levels, so no step past
    // +2 exists to disable.
    expect(find.byKey(const Key('adjust-option-1')), findsNothing);
    expect(find.byKey(const Key('adjust-option-2')), findsNothing);
    expect(find.byKey(const Key('adjust-option--4')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('adjust-option-original')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-option-original')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-done')));
    await tester.pumpAndSettle();
    expect(find.text('Preview: As designed'), findsOneWidget);
    // "Now" is the current level, "After" the published targets.
    expect(find.text('8–12 reps × 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(h.backend.adjustmentCalls.last['p_level'], 0);
    await expectLevel(tester, 'As designed');
  });

  testWidgets('"Undo last change" sends the previous level with undo', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await setLevel(-1);
    h.container.invalidate(currentAdjustmentProvider(enrollmentId));
    await tester.pumpAndSettle();
    await openMenu(tester);
    await tester.tap(find.byKey(const Key('adjust-plan-undo-last')));
    await tester.pumpAndSettle();
    final call = h.backend.adjustmentCalls.last;
    expect(call['p_level'], 0);
    expect(call['p_source'], 'undo');
    await expectLevel(tester, 'As designed');
  });

  testWidgets('offline preview: the message, Apply disabled, then retry', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    h.backend.failNextWithKind(
      MockOperation.fetchCurrentAdjustment,
      AzmErrorKind.network,
    );
    await openOption(tester, 'adjust-option-1');
    expect(find.byKey(const Key('adjust-preview-offline')), findsOneWidget);
    expect(
      find.text('Connect to the internet to change your plan'),
      findsWidgets,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(const Key('adjust-apply')),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
    expect(h.backend.adjustmentCalls, isEmpty);
  });

  testWidgets('offline Apply is never queued; a retry reuses the client id', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    h.backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.network,
    );
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-apply-offline')), findsOneWidget);
    expect(
      await h.backend.fetchCurrentAdjustment(enrollmentId: enrollmentId),
      isNull,
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(h.backend.adjustmentCalls, hasLength(2));
    expect(
      h.backend.adjustmentCalls.first['p_client_adjustment_id'],
      h.backend.adjustmentCalls.last['p_client_adjustment_id'],
    );
    await expectLevel(tester, 'A little harder');
  });

  testWidgets('a server error shows the message and Apply retries', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option--2');
    h.backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.server,
    );
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-apply-error')), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    await expectLevel(tester, 'Much easier');
  });

  testWidgets('QA2-F04: a server error reading the preview is not called '
      'offline', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    h.backend.failNextWithKind(
      MockOperation.fetchCurrentAdjustment,
      AzmErrorKind.server,
    );
    await openOption(tester, 'adjust-option-1');
    expect(find.byKey(const Key('adjust-preview-error')), findsOneWidget);
    expect(find.byKey(const Key('adjust-preview-offline')), findsNothing);
    expect(find.byKey(const Key('adjust-apply-offline')), findsNothing);
    expect(
      find.text('Connect to the internet to change your plan'),
      findsNothing,
    );
  });

  testWidgets('QA2-F06: a failed Apply of a cancelled preview does not '
      'carry into the next preview', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    h.backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.network,
    );
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-apply-offline')), findsOneWidget);
    await tester.tap(find.byKey(const Key('adjust-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-preview')), findsNothing);

    await openOption(tester, 'adjust-option-1');
    expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
    expect(find.byKey(const Key('adjust-apply-offline')), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(const Key('adjust-apply')),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('ADJUSTMENT_UNAVAILABLE closes the preview and hides the entry', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    h.backend.adjustmentAvailable = false;
    await openOption(tester, 'adjust-option-1');
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-preview')), findsNothing);
    expect(
      find.text('Adjusting the plan is not available yet.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
  });

  testWidgets('ENROLLMENT_NOT_ACTIVE closes the preview and refreshes', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    final tick = h.container.read(enrollmentRefreshTickProvider);
    h.backend.failNext(
      MockOperation.adjustProgramDifficulty,
      AzmErrorCode.enrollmentNotActive,
    );
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjust-preview')), findsNothing);
    expect(h.container.read(enrollmentRefreshTickProvider), tick + 1);
    expect(find.byKey(const Key('program-schedule')), findsOneWidget);
  });

  testWidgets('a workout in progress: "Applies from your next workout"', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await h.controller.start(
      enrollmentId: enrollmentId,
      programDayId: Fixture.dayTwo,
      release: await h.release(MockBackend.workoutReleaseTwoId),
      contentLocale: 'en',
    );
    await h.settle();
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    await openOption(tester, 'adjust-option-1');
    expect(find.byKey(const Key('adjust-preview-in-progress')), findsOneWidget);
    expect(find.text('Applies from your next workout'), findsOneWidget);
    h.dispose();
  });

  testWidgets('the unavailable flag hides only the entry', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    expect(adjustPlanEnabled, isTrue);
    h.container.read(adjustmentUnavailableProvider.notifier).state = true;
    await tester.pumpAndSettle();
    await openMenu(tester);
    expect(find.byKey(const Key('adjust-plan-entry')), findsNothing);
    expect(find.byKey(const Key('schedule-leave')), findsOneWidget);
  });

  testWidgets('QA2-F09: the offline preview is titled "You\'re offline", not '
      '"showing saved data"', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    h.backend.failNextWithKind(
      MockOperation.fetchCurrentAdjustment,
      AzmErrorKind.network,
    );
    await openOption(tester, 'adjust-option-1');
    final offline = find.byKey(const Key('adjust-preview-offline'));
    expect(offline, findsOneWidget);
    expect(
      find.descendant(of: offline, matching: find.text("You're offline")),
      findsOneWidget,
    );
    expect(find.text('Offline. Showing saved data.'), findsNothing);
  });

  testWidgets('QA2-F09: the Arabic offline title', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.arabic);
    h.backend.failNextWithKind(
      MockOperation.fetchCurrentAdjustment,
      AzmErrorKind.network,
    );
    await openOption(tester, 'adjust-option-1');
    expect(find.text('أنت غير متصل بالإنترنت'), findsOneWidget);
    expect(find.text('غير متصل. تُعرض البيانات المحفوظة.'), findsNothing);
  });

  testWidgets('QA2-F10: the preview covers the tab bar (root navigator)', (
    tester,
  ) async {
    // DR3: the plan itself is on the root navigator now, so neither it nor
    // the preview over it shows the bar.
    await pumpSchedule(tester, locale: AzmLocales.english);
    expect(find.byType(NavigationBar), findsNothing);
    await openOption(tester, 'adjust-option-1');
    expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byKey(const Key('adjust-cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const Key('program-schedule')), findsOneWidget);
  });

  testWidgets('QA2-F11: an offline snackbar Undo says so', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    expect(find.text('Your plan was updated'), findsOneWidget);
    h.backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.network,
    );
    await tester.tap(find.byKey(const Key('adjust-plan-snackbar-undo')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Connect to the internet to change your plan'),
      ),
      findsOneWidget,
    );
    await expectLevel(tester, 'A little harder');
  });

  testWidgets('QA2-F11: a server error on the snackbar Undo is shown', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    h.backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.server,
    );
    await tester.tap(find.byKey(const Key('adjust-plan-snackbar-undo')));
    await tester.pumpAndSettle();
    final l10n = lookupAppL10n(AzmLocales.english);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(
          const AzmFailure(kind: AzmErrorKind.server).localizedMessage(l10n),
        ),
      ),
      findsOneWidget,
    );
    // The failure does not linger into the entry's next preview.
    expect(h.container.read(planAdjustmentControllerProvider).failure, isNull);
  });

  testWidgets('QA2-F11: a successful snackbar Undo confirms it', (
    tester,
  ) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-plan-snackbar-undo')));
    await tester.pump();
    await tester.pumpAndSettle();
    await expectLevel(tester, 'As designed');
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Your plan was updated'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('QA2-F26: ENROLLMENT_NOT_ACTIVE shows its message in the '
      'snackbar', (tester) async {
    await pumpSchedule(tester, locale: AzmLocales.english);
    await openOption(tester, 'adjust-option-1');
    h.backend.failNext(
      MockOperation.adjustProgramDifficulty,
      AzmErrorCode.enrollmentNotActive,
    );
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pumpAndSettle();
    final l10n = lookupAppL10n(AzmLocales.english);
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(
          AzmFailure.code(AzmErrorCode.enrollmentNotActive)
              .localizedMessage(l10n),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('QA2-F16: the stacked 200 % cells come from the ARB', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSchedule(tester, locale: AzmLocales.arabic);
    await openOption(tester, 'adjust-option-1');
    final l10n = lookupAppL10n(AzmLocales.arabic);
    final now = l10n.ux2AdjustStackedNow('');
    final after = l10n.ux2AdjustStackedAfter('');
    bool starts(Widget w, String prefix) =>
        w is Text && (w.data?.startsWith(prefix) ?? false);
    // RP2: the coach and the headline (d107) sit above the tables.
    for (var step = 0; step < 20; step++) {
      if (find.byWidgetPredicate((w) => starts(w, now)).evaluate().isNotEmpty) {
        break;
      }
      await tester.drag(
        find.byKey(const Key('adjust-preview')),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
    }
    expect(find.byWidgetPredicate((w) => starts(w, now)), findsWidgets);
    expect(find.byWidgetPredicate((w) => starts(w, after)), findsWidgets);
  });

  group('QA2-F26: preview states', () {
    final pending = Completer<AdjustmentPreview>();

    testWidgets('loading shows the skeleton and keeps Apply disabled', (
      tester,
    ) async {
      h.dispose();
      h = WorkoutHarness(
        overrides: <Override>[
          adjustmentPreviewProvider.overrideWith(
            (ref, query) => pending.future,
          ),
        ],
      );
      await pumpSchedule(tester, locale: AzmLocales.english);
      await openOption(tester, 'adjust-option-1');
      expect(find.byKey(const Key('adjust-preview-loading')), findsOneWidget);
      expect(find.text('Your coach is working on it…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.byKey(const Key('adjust-apply')),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('"nothing remaining" shows the empty state', (tester) async {
      h.dispose();
      h = WorkoutHarness(
        overrides: <Override>[
          adjustmentPreviewProvider.overrideWith(
            (ref, query) async => AdjustmentPreview(
              enrollmentId: query.enrollmentId,
              currentLevel: 0,
              targetLevel: query.level ?? 1,
              remainingDays: 0,
              groups: const <AdjustmentPreviewGroup>[],
            ),
          ),
        ],
      );
      await pumpSchedule(tester, locale: AzmLocales.english);
      await openOption(tester, 'adjust-option-1');
      expect(find.byKey(const Key('adjust-preview')), findsOneWidget);
      expect(find.text('No remaining workouts to change.'), findsOneWidget);
      expect(find.text('Nothing here yet'), findsOneWidget);
    });
  });

  test(
    'S18: the preview equals the mock server snapshot at the same level',
    () async {
      final c = WorkoutHarness();
      addTearDown(c.dispose);
      final enrollment = await c.enroll();
      for (final level in <int>[-2, -1, 1, 2]) {
        final schedule = await c.container.read(programScheduleProvider.future);
        final release = await c.release(MockBackend.workoutReleaseTwoId);
        final preview = AdjustmentPreview.build(
          schedule: schedule!,
          releases: <String, WorkoutReleaseView>{
            MockBackend.workoutReleaseTwoId: release,
          },
          currentLevel: 0,
          targetLevel: level,
        );
        final rows = <String, ItemSnapshot>{
          for (final row in preview.groups.single.rows)
            row.workoutItemId: row.after,
        };
        await c.backend.adjustProgramDifficulty(
          clientAdjustmentId: 'level-$level',
          enrollmentId: enrollment.enrollmentId,
          level: level,
          source: AdjustmentSource.userChoice,
        );
        final started = await c.backend.startWorkout(
          clientSessionId: 'c-$level',
          enrollmentId: enrollment.enrollmentId,
          programDayId: Fixture.dayTwo,
          startedAt: c.clock.now(),
        );
        for (final row in started.exercises) {
          final kind = row.prescription.block.kind;
          if (kind != BlockKind.straight && kind != BlockKind.circuit) continue;
          final after = rows[row.workoutItemId]!;
          expect(after.targetMin, row.prescription.item.targetMin);
          expect(after.targetMax, row.prescription.item.targetMax);
          expect(after.sets, row.prescription.item.sets);
        }
        c.clock.advance(const Duration(minutes: 5));
        await c.backend.abandonWorkout(
          clientSessionId: 'c-$level',
          finishedAt: c.clock.now(),
        );
        // Back to 0 so the next level is a change from the published values.
        await c.backend.adjustProgramDifficulty(
          clientAdjustmentId: 'reset-$level',
          enrollmentId: enrollment.enrollmentId,
          level: 0,
          source: AdjustmentSource.undo,
        );
      }
    },
  );
}
