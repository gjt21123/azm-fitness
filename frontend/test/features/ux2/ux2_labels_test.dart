import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';

/// Holds the next plan adjustment until the test releases it, so the busy
/// state can be seen.
class _HeldAdjustmentBackend extends MockBackend {
  _HeldAdjustmentBackend({super.clock});

  Completer<void>? hold;

  @override
  Future<EnrollmentAdjustment> adjustProgramDifficulty({
    required String clientAdjustmentId,
    required String enrollmentId,
    required int level,
    required AdjustmentSource source,
  }) async {
    final gate = hold;
    hold = null;
    if (gate != null) await gate.future;
    return super.adjustProgramDifficulty(
      clientAdjustmentId: clientAdjustmentId,
      enrollmentId: enrollmentId,
      level: level,
      source: source,
    );
  }
}

/// UX2: QA2-F16 (the player's active time is one ARB sentence) and QA2-F17
/// (the adjust-plan busy spinner keeps a spoken name).
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  // QA2-F16's player active-time line is gone: the reference player shows
  // no running total (RP3, d034/d120); the result page's Time is formatted
  // in code (`formatTimer`), and its spoken label still comes from
  // `summaryActiveDuration`.

  testWidgets('QA2-F17: Apply in flight keeps a spoken name', (tester) async {
    final handle = tester.ensureSemantics();
    late final _HeldAdjustmentBackend backend;
    h = WorkoutHarness(
      backend: backend = _HeldAdjustmentBackend(clock: () => h.clock.now()),
    );
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await h.enroll();
    await pumpApp(tester, AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    // CL1b: the ⋮ menu's "Adjust difficulty" opens the picker; a row
    // selects, Done goes on.
    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-plan-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-option-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('adjust-done')));
    await tester.pumpAndSettle();

    final gate = backend.hold = Completer<void>();
    await tester.tap(find.byKey(const Key('adjust-apply')));
    await tester.pump();
    expect(find.byKey(const Key('adjust-apply')), findsNothing);
    expect(find.bySemanticsLabel('Please wait'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Your plan was updated'), findsOneWidget);
    handle.dispose();
  });
}
