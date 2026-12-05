import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SR4 (gap G-02) through the real router and the contract mocks: "Skip
/// exercise" on the work card, its confirmation only when sets of the
/// exercise are already logged, and "Previous" back across a block — in
/// English LTR and Arabic RTL.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    await h.enroll();
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  /// Day 2 started from the preview; the 60 s warm-up runs out by itself,
  /// so push-up set 1 is on screen.
  Future<void> toPushUpSetOne(WidgetTester tester) async {
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();
    h.tick(const Duration(seconds: 60));
    await h.settle();
    await tester.pumpAndSettle();
    expect(h.workout!.session.stepIndex, 1);
  }

  Future<void> tapInPlayer(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-player')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  const skipExercise = Key('player-skip-exercise');
  const previous = Key('player-previous');

  testWidgets('"Skip exercise" moves to the next exercise without asking '
      'when nothing is logged; "Previous" goes back (English LTR)', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, AzmLocales.english);
    await toPushUpSetOne(tester);

    final button = find.byKey(skipExercise);
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    // RP3b (p097): a glyph square; "Skip" is its tooltip and label.
    expect(find.byTooltip('Skip'), findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: 'Skip',
        hint: 'Skip the rest of this exercise and go to the next one',
        isButton: true,
        hasTapAction: true,
        isEnabled: true,
        hasEnabledState: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(Directionality.of(tester.element(button)), TextDirection.ltr);

    await tapInPlayer(tester, button);
    expect(find.byType(Dialog), findsNothing, reason: 'nothing logged');
    expect(h.workout!.session.stepIndex, 5);
    expect(find.text('Bodyweight Squat'), findsOneWidget);
    expect(
      h.workout!.session.setLogs
          .where((log) => log.completionState == SetCompletionState.skipped)
          .length,
      2,
    );

    // "Previous" crosses back into the push-up block, onto its last set.
    await tapInPlayer(tester, find.byKey(previous));
    expect(h.workout!.session.stepIndex, 3);
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.byKey(const Key('player-editing-logged')), findsOneWidget);
    h.dispose();
    semantics.dispose();
  });

  testWidgets('asks first when a set of the exercise is logged; Cancel keeps '
      'everything (English LTR)', (tester) async {
    await pumpApp(tester, AzmLocales.english);
    await toPushUpSetOne(tester);
    await tapInPlayer(tester, find.byKey(const Key('player-log-set')));
    expect(find.byKey(const Key('player-rest')), findsOneWidget);
    expect(find.byKey(skipExercise), findsNothing, reason: 'not on a rest');
    await tapInPlayer(tester, find.byKey(const Key('player-skip-rest')));
    expect(h.workout!.currentStep!.setNumber, 2);
    final logs = h.workout!.session.setLogs.length;

    await tapInPlayer(tester, find.byKey(skipExercise));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Skip this exercise?'), findsOneWidget);
    expect(
      find.text(
        'Sets logged: 1 of 2. They are kept, and the other sets are '
        'recorded as skipped.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(h.workout!.session.stepIndex, 3);
    expect(h.workout!.session.setLogs, hasLength(logs));

    await tapInPlayer(tester, find.byKey(skipExercise));
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(h.workout!.session.stepIndex, 5);
    expect(h.workout!.session.setLogs, hasLength(logs + 1));
    h.dispose();
  });

  testWidgets('Arabic RTL: mirrored glyph, Arabic confirmation, skip', (
    tester,
  ) async {
    await pumpApp(tester, AzmLocales.arabic);
    await toPushUpSetOne(tester);

    final button = find.byKey(skipExercise);
    expect(Directionality.of(tester.element(button)), TextDirection.rtl);
    expect(find.byTooltip('تخطَّ'), findsOneWidget);
    expect(find.byTooltip('Skip'), findsNothing);
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.skip_previous)),
      findsOneWidget,
      reason: '"next" points left',
    );

    await tapInPlayer(tester, find.byKey(const Key('player-log-set')));
    await tapInPlayer(tester, find.byKey(const Key('player-skip-rest')));
    await tapInPlayer(tester, button);
    expect(find.text('تخطّي هذا التمرين؟'), findsOneWidget);
    expect(
      find.text(
        'المجموعات المسجّلة: 1 من 2. ستبقى كما هي، وتُسجَّل بقية '
        'المجموعات متخطّاة.',
      ),
      findsOneWidget,
    );
    expect(find.text('إلغاء'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(h.workout!.session.stepIndex, 5);
    expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
    h.dispose();
  });
}
