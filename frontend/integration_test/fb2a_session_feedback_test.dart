import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// FB2a on the device, on contract mocks, with the real SharedPreferences
/// store (RFC-0004 §D.1, §D.2, §B.4):
///
///   Phase A: flutter test integration_test/fb2a_session_feedback_test.dart \
///              -d DEVICE --no-uninstall --dart-define=AZM_E2E_PHASE=A
///   (host: adb shell am force-stop com.azm.fit)
///   Phase B: the same with AZM_E2E_PHASE=B
///
/// Phase A (Arabic RTL) finishes day 1 with the backend offline, rates it
/// "too hard" on the result screen and stops before any replay: the answer
/// is only in the stored document. Phase B (English LTR) restores after the
/// kill, replays the start, the set, `complete_workout` and only then the
/// feedback upsert; then ends day 2 early through the quit sheet twice:
/// once with *pain* (safety copy, no write) and once with *no time* (sent
/// after `abandon_workout`). Each `SHOT <name>` line is followed by a hold
/// for a host `adb exec-out screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const store = SharedPreferencesWorkoutSessionStore();
  const hold = Duration(seconds: 5);

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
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
        // The tones are not under test; the emulator's MediaPlayer threw on
        // dispose after the first phase A run had passed every assertion.
        workoutCuePlayerProvider.overrideWithValue(RecordingWorkoutCuePlayer()),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  Future<void> scrollSummaryTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('phase A: rate a workout finished offline, then stop', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    await store.clear();
    final backend = _SwitchableBackend()..offline = true;
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final container = await boot(backend, AzmLocales.arabic);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    final release = await backend.fetchWorkoutRelease(
      locale: 'ar',
      workoutReleaseId: MockBackend.workoutReleaseOneId,
    );
    await controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: _dayOne,
      release: release!,
      contentLocale: 'ar',
    );
    container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
    await controller.logSet(durationSeconds: 60);
    await pumpUntil(
      tester,
      () => workout().phase == WorkoutPhase.completing,
      reason: 'the completion is queued offline',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback-feel')), findsOneWidget);
    expect(find.text('كيف كان التمرين؟'), findsOneWidget);
    await scrollSummaryTo(tester, find.byKey(const Key('feedback-feel-skip')));
    await shot(tester, 'ar_feel_unanswered_offline');

    await tapReliably(
      tester,
      find.byKey(const Key('feedback-feel-too_hard')),
      until: () => workout().session.feedback?.feel == SessionFeel.tooHard,
    );
    expect(find.byKey(const Key('feedback-feel-thanks')), findsOneWidget);
    await shot(tester, 'ar_feel_answered_offline');

    final stored = await store.load();
    expect(stored!.pendingFeedback?.feel, SessionFeel.tooHard);
    expect(stored.completionSynced, isFalse);
    expect(stored.startSynced, isFalse);
    expect(backend.feedbackWrites, isEmpty);
    mark(
      'FB2A-A-READY-FOR-KILL client=${stored.clientSessionId} '
      'pending_feedback=${stored.pendingFeedback!.toJson()}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: restore, replay in order, then the quit sheet', (
    tester,
  ) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final backend = _SwitchableBackend();
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final container = await boot(backend, AzmLocales.english);
    addTearDown(container.dispose);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await controller.restore();
    mark('FB2A-B-RESTORED client=${workout().clientSessionId}');
    await pumpUntil(
      tester,
      () => workout().session.pendingFeedback == null,
      reason: 'the replay delivers the answer',
    );
    expect(workout().phase, WorkoutPhase.completed);
    expect(backend.calls, <String>[
      'start_workout',
      'record_set_logs',
      'complete_workout',
      'session_feedback',
    ]);
    expect(backend.feedbackWrites.single['feel'], 'too_hard');
    mark('FB2A-B-REPLAY-ORDER ${backend.calls.join(' > ')}');

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();
    await scrollSummaryTo(
      tester,
      find.byKey(const Key('feedback-feel-thanks')),
    );
    await shot(tester, 'en_feel_answered_after_replay');
    await scrollSummaryTo(tester, find.byKey(const Key('summary-done')));
    await tapReliably(
      tester,
      find.byKey(const Key('summary-done')),
      until: () => container.read(activeWorkoutControllerProvider) == null,
    );

    Future<void> startDayTwoAndEnd() async {
      final release = await backend.fetchWorkoutRelease(
        locale: 'en',
        workoutReleaseId: MockBackend.workoutReleaseTwoId,
      );
      await controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: _dayTwo,
        release: release!,
        contentLocale: 'en',
      );
      container.read(routerProvider).go(workoutPlayerLocation);
      await tester.pumpAndSettle();
      await controller.logSet(reps: 8);
      await tester.pumpAndSettle();
      // RP3b (1.8.0 p102): Back opens the light overlay; "Do it later"
      // opens the blue quit screen (p103).
      await tapReliably(
        tester,
        find.byKey(const Key('player-abandon')),
        until: () =>
            find.byKey(const Key('quit-overlay')).evaluate().isNotEmpty,
      );
      await tapReliably(
        tester,
        find.byKey(const Key('quit-later')),
        until: () =>
            find.byKey(const Key('feedback-quit-sheet')).evaluate().isNotEmpty,
      );
      // DR8: reasons 4–6 are behind "More" (three reasons first).
      await tapReliably(
        tester,
        find.byKey(const Key('feedback-quit-more')),
        until: () =>
            find.byKey(const Key('feedback-quit-pain')).evaluate().isNotEmpty,
      );
    }

    // Pain: the safety copy, then nothing is stored or sent.
    await startDayTwoAndEnd();
    await shot(tester, 'en_quit_sheet');
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-pain')),
      until: () => find
          .byKey(const Key('feedback-quit-pain-safety'))
          .evaluate()
          .isNotEmpty,
    );
    await shot(tester, 'en_quit_pain_safety');
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-pain-ok')),
      until: () =>
          container.read(activeWorkoutControllerProvider)?.isFinished ?? false,
    );
    await controller.inFlightFlush;
    expect(workout().phase, WorkoutPhase.abandoned);
    expect(backend.feedbackWrites, hasLength(1), reason: 'pain is never sent');
    mark('FB2A-B-PAIN writes=${backend.feedbackWrites.length}');
    await scrollSummaryTo(tester, find.byKey(const Key('summary-done')));
    await tapReliably(
      tester,
      find.byKey(const Key('summary-done')),
      until: () => container.read(activeWorkoutControllerProvider) == null,
    );

    // No time: RP3b holds it while the workout waits for later (p104),
    // and a later "Quit" sends it after abandon_workout.
    await startDayTwoAndEnd();
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-no_time')),
      until: () =>
          container
              .read(activeWorkoutControllerProvider)
              ?.session
              .heldQuitReason !=
          null,
    );
    await controller.abandon();
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => backend.feedbackWrites.length == 2,
      reason: 'the reason follows abandon_workout',
    );
    expect(backend.feedbackWrites.last['quit_reason'], 'no_time');
    final tail = backend.calls.sublist(backend.calls.length - 2);
    expect(tail, <String>['abandon_workout', 'session_feedback']);
    container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();
    await shot(tester, 'en_summary_after_no_time');
    mark('FB2A-B-DONE ${backend.calls.join(' > ')}');
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
  });
}

const String _dayOne = 'd1000000-0000-4000-8000-000000000001';
const String _dayTwo = 'd1000000-0000-4000-8000-000000000002';

/// The mock with a network switch and a log of the runtime writes.
class _SwitchableBackend extends MockBackend {
  bool offline = false;
  final List<String> calls = <String>[];

  void _call(String name) {
    if (offline) throw const AzmFailure(kind: AzmErrorKind.network);
    calls.add(name);
  }

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    _call('start_workout');
    return super.startWorkout(
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      startedAt: startedAt,
      substitutions: substitutions,
    );
  }

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) {
    _call('record_set_logs');
    return super.recordSetLogs(clientSessionId: clientSessionId, sets: sets);
  }

  @override
  Future<CompleteWorkoutResult> completeWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    required int activeDurationSeconds,
  }) {
    _call('complete_workout');
    return super.completeWorkout(
      clientSessionId: clientSessionId,
      finishedAt: finishedAt,
      activeDurationSeconds: activeDurationSeconds,
    );
  }

  @override
  Future<AbandonWorkoutResult> abandonWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    int? activeDurationSeconds,
  }) {
    _call('abandon_workout');
    return super.abandonWorkout(
      clientSessionId: clientSessionId,
      finishedAt: finishedAt,
      activeDurationSeconds: activeDurationSeconds,
    );
  }

  @override
  Future<void> upsertSessionFeedback({
    required String sessionId,
    String? feel,
    String? quitReason,
  }) {
    _call('session_feedback');
    return super.upsertSessionFeedback(
      sessionId: sessionId,
      feel: feel,
      quitReason: quitReason,
    );
  }
}
