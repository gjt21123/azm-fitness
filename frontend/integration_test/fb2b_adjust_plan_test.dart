import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// FB2b on the device, on contract mocks (RFC-0004 §D.3):
///
///   flutter test integration_test/fb2b_adjust_plan_test.dart -d DEVICE
///
/// Arabic RTL: the schedule's entry, the sheet, the before/after preview,
/// Apply, the snackbar's Undo, "Undo last change"; an offline Apply is not
/// queued; English LTR: a workout started after the change carries the
/// scaled snapshot and the player shows "Adjusted: a little harder". Each
/// `SHOT <name>` line is followed by a hold for a host `adb exec-out
/// screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);
  const dayTwo = 'd1000000-0000-4000-8000-000000000002';

  /// D-063: verify the schedule-owned relative current value, then close.
  Future<void> expectLevel(WidgetTester tester, String name) async {
    await tapReliably(tester, find.byKey(const Key('schedule-plan-controls')));
    expect(
      tester.widget<Text>(find.byKey(const Key('adjust-plan-current'))).data,
      contains(name),
    );
    await tapReliably(tester, find.byKey(const Key('schedule-controls-close')));
  }

  /// D-063: the pinned entry opens the schedule-owned relative picker.
  Future<void> tapEntry(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tapReliably(tester, find.byKey(const Key('schedule-plan-controls')));
    await tester.tap(find.byKey(const Key('adjust-plan-entry')));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  testWidgets('adjust plan: sheet, preview, apply, undo, player label', (
    tester,
  ) async {
    await const SharedPreferencesWorkoutSessionStore().clear();
    final backend = MockBackend();
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        getReadySecondsProvider.overrideWithValue(0),
        workoutCuePlayerProvider.overrideWithValue(RecordingWorkoutCuePlayer()),
      ],
    );
    addTearDown(container.dispose);
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    // RP2b: the current level sits under the plan's title (p141).
    await expectLevel(tester, 'كما صُممت');
    await shot(tester, 'ar_schedule_entry');

    await tapEntry(tester);
    expect(find.byKey(const Key('adjust-plan-sheet')), findsOneWidget);
    await shot(tester, 'ar_sheet');
    await tapReliably(tester, find.byKey(const Key('adjust-option-1')));
    await tapReliably(tester, find.byKey(const Key('adjust-done')));
    expect(find.text('معاينة: أصعب قليلاً'), findsOneWidget);
    await shot(tester, 'ar_preview');

    // Offline: Apply is refused and nothing is queued.
    backend.failNextWithKind(
      MockOperation.adjustProgramDifficulty,
      AzmErrorKind.network,
    );
    await tapReliably(tester, find.byKey(const Key('adjust-apply')));
    expect(find.byKey(const Key('adjust-apply-offline')), findsOneWidget);
    await shot(tester, 'ar_preview_offline');
    expect(
      await backend.fetchCurrentAdjustment(
        enrollmentId: enrollment.enrollmentId,
      ),
      isNull,
    );
    await tapReliably(tester, find.text('أعد المحاولة'));
    await tapReliably(tester, find.byKey(const Key('adjust-apply')));
    expect(find.text('تم تعديل خطتك'), findsOneWidget);
    await shot(tester, 'ar_applied_snackbar');
    await expectLevel(tester, 'أصعب قليلاً');
    final calls = backend.adjustmentCalls;
    expect(calls, hasLength(2));
    expect(
      calls.first['p_client_adjustment_id'],
      calls.last['p_client_adjustment_id'],
    );

    // Snackbar Undo, then change again and use the persistent row.
    await tester.tap(find.byKey(const Key('adjust-plan-snackbar-undo')));
    await tester.pumpAndSettle();
    await expectLevel(tester, 'كما صُممت');
    expect(calls.last['p_source'], 'undo');
    await tapEntry(tester);
    await tapReliably(tester, find.byKey(const Key('adjust-option--1')));
    await tapReliably(tester, find.byKey(const Key('adjust-done')));
    await tapReliably(tester, find.byKey(const Key('adjust-apply')));
    await expectLevel(tester, 'أسهل قليلاً');
    await tapReliably(tester, find.byKey(const Key('schedule-plan-controls')));
    await shot(tester, 'ar_undo_last_row');
    await tapReliably(tester, find.byKey(const Key('adjust-plan-undo-last')));
    await expectLevel(tester, 'كما صُممت');
    expect(calls.last['p_level'], 0);
    expect(calls.last['p_source'], 'undo');

    // English: +1, then a workout carries the scaled snapshot and the label.
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await tester.pumpAndSettle();
    await tapEntry(tester);
    await tapReliably(tester, find.byKey(const Key('adjust-option-1')));
    await tapReliably(tester, find.byKey(const Key('adjust-done')));
    await shot(tester, 'en_preview');
    await tapReliably(tester, find.byKey(const Key('adjust-apply')));
    await expectLevel(tester, 'A little harder');
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: MockBackend.workoutReleaseTwoId,
    );
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    await controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: dayTwo,
      release: release!,
      contentLocale: 'en',
    );
    container.read(routerProvider).go(workoutPlayerLocation);
    await pumpUntil(
      tester,
      () => container.read(activeWorkoutControllerProvider)!.plan.hasSnapshot,
      reason: 'start_workout answered',
    );
    await tester.pumpAndSettle();
    expect(find.text('Adjusted: a little harder'), findsOneWidget);
    expect(
      container.read(activeWorkoutControllerProvider)!.plan.adjustmentLevel,
      1,
    );
    await shot(tester, 'en_player_label');
    await controller.abandon();
    await tester.pumpAndSettle();
    mark('DONE fb2b');
  });
}
