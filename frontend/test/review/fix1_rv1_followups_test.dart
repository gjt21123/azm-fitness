import 'dart:async';
import 'dart:convert';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/profile/application/account_deletion_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/review/application/review_prompt_controller.dart';
import 'package:azm_app/features/review/data/review_prompt_store.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/reminder_test_support.dart';
import '../support/workout_test_harness.dart';

/// FIX1: regression tests for RV1-F02, F03 and F06–F08 beyond the
/// reproductions in `rv1_w14f_findings_test.dart`.

/// `delete_my_account` held open until the test releases it.
class _HeldDeletionBackend extends MockBackend {
  final Completer<void> release = Completer<void>();

  @override
  Future<void> deleteMyAccount() async {
    await release.future;
    return super.deleteMyAccount();
  }
}

/// Holds the next `upsertSessionFeedback` until [hold] completes.
class _HeldFeedbackBackend extends MockBackend {
  _HeldFeedbackBackend({super.clock});

  Completer<void>? hold;

  @override
  Future<void> upsertSessionFeedback({
    required String sessionId,
    String? feel,
    String? quitReason,
  }) async {
    final gate = hold;
    hold = null;
    if (gate != null) await gate.future;
    return super.upsertSessionFeedback(
      sessionId: sessionId,
      feel: feel,
      quitReason: quitReason,
    );
  }
}

/// A history of three completed sessions: enough for rule 3.
class _HistoryBackend extends MockBackend {
  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async =>
      <WorkoutSessionSummary>[
        for (var i = 0; i < 3; i++)
          WorkoutSessionSummary(
            id: 'history-$i',
            clientSessionId: 'history-client-$i',
            planDayId: Fixture.dayOne,
            status: WorkoutSessionStatus.completed,
            startedAt: DateTime.utc(2026, 8, 1 + i),
          ),
      ];
}

/// A reminder offer that claims the first summary it is asked about.
class _FirstClaimReminderGate implements PostWorkoutReminderOfferGate {
  _FirstClaimReminderGate({this.claims = true});

  final bool claims;
  int calls = 0;

  @override
  Future<bool> claimsSummary(String clientSessionId) async {
    calls++;
    return claims && calls == 1;
  }
}

/// The review store whose read fails, counting the reads.
class _FailingReviewPromptStore implements ReviewPromptStore {
  int reads = 0;

  @override
  Future<bool> hasAsked() {
    reads++;
    return Future<bool>.error(StateError('unreadable'));
  }

  @override
  Future<void> markAsked() async {}
}

/// The review already asked in this run.
class _AskedThisRun extends ReviewPromptController {
  @override
  bool build() => true;
}

const AppConfig _mockConfig = AppConfig(
  backendMode: BackendMode.mock,
  supabaseUrl: '',
  supabasePublishableKey: '',
);

void main() {
  group('RV1-F02 deletion without a screen', () {
    const email = 'fix1@example.test';

    Future<(ProviderContainer, _HeldDeletionBackend)> signedIn() async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'azm.paywall_offer_shown.v1.afterThirdWorkout.u': true,
      });
      final backend = _HeldDeletionBackend()..addConfirmedAccount(email);
      final container = ProviderContainer(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_mockConfig),
          mockBackendProvider.overrideWithValue(backend),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          ...reminderOverrides(
            store: InMemoryReminderStore(),
            scheduler: FakeReminderScheduler(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .signInWithPassword(email: email, password: 'password-123');
      return (container, backend);
    }

    test(
      'the wipe runs and the session ends after the screen is gone',
      () async {
        final (container, backend) = await signedIn();
        final screen = container.listen(
          accountDeletionControllerProvider,
          (_, _) {},
        );
        final deletion = container
            .read(accountDeletionControllerProvider.notifier)
            .delete();
        // The user leaves by a tab: the screen stops listening.
        screen.close();
        await Future<void>.delayed(Duration.zero);
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.signedIn,
          reason: 'nothing ends before the server answers',
        );
        backend.release.complete();
        await deletion;

        expect(backend.deletedAccounts, 1);
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.signedOut,
        );
        final preferences = await SharedPreferences.getInstance();
        expect(
          preferences.getKeys().where((key) => key.startsWith('azm.')),
          isEmpty,
          reason: 'the local wipe ran before the session ended',
        );
      },
    );

    test('a failed deletion keeps the account signed in', () async {
      final (container, backend) = await signedIn();
      backend.failNextWithKind(
        MockOperation.deleteMyAccount,
        AzmErrorKind.server,
      );
      final screen = container.listen(
        accountDeletionControllerProvider,
        (_, _) {},
      );
      final deletion = container
          .read(accountDeletionControllerProvider.notifier)
          .delete();
      screen.close();
      backend.release.complete();
      await deletion;

      expect(backend.deletedAccounts, 0);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.signedIn,
      );
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getBool('azm.paywall_offer_shown.v1.afterThirdWorkout.u'),
        isTrue,
        reason: 'nothing is wiped while the account still exists',
      );
    });

    test(
      'with the screen still open, only "Continue" ends the session',
      () async {
        final (container, backend) = await signedIn();
        final screen = container.listen(
          accountDeletionControllerProvider,
          (_, _) {},
        );
        addTearDown(screen.close);
        final deletion = container
            .read(accountDeletionControllerProvider.notifier)
            .delete();
        backend.release.complete();
        await deletion;

        expect(
          container.read(accountDeletionControllerProvider).phase,
          AccountDeletionPhase.deleted,
        );
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.signedIn,
          reason: 'the deleted state is shown until the user continues',
        );
        container.read(accountDeletionControllerProvider.notifier).finish();
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.signedOut,
        );
      },
    );
  });

  group('RV1-F03 the suggestion reads the sessions before the summary', () {
    final enrolledOn = DateTime.utc(2026, 9, 1);
    final now = DateTime.utc(2026, 9, 20, 12);

    WorkoutSessionSummary session(String id, int day) => WorkoutSessionSummary(
      id: id,
      clientSessionId: 'client-$id',
      planDayId: 'day-$id',
      status: WorkoutSessionStatus.completed,
      startedAt: DateTime.utc(2026, 9, day, 7),
      finishedAt: DateTime.utc(2026, 9, day, 8),
    );

    SuggestionDirection? evaluate(
      Map<String, SessionFeel> feel, {
      required String current,
    }) => FeedbackSuggestionRule.evaluate(
      sessions: <WorkoutSessionSummary>[
        session('a', 10),
        session('b', 12),
        session('c', 14),
      ],
      feelBySessionId: feel,
      enrolledOn: enrolledOn,
      now: now,
      currentClientSessionId: current,
    );

    test('the unrated current session does not hide two earlier ratings', () {
      expect(
        evaluate(<String, SessionFeel>{
          'a': SessionFeel.tooEasy,
          'b': SessionFeel.tooEasy,
        }, current: 'client-c'),
        SuggestionDirection.harder,
      );
    });

    test('the current session never counts, rated or not', () {
      expect(
        evaluate(<String, SessionFeel>{
          'b': SessionFeel.tooHard,
          'c': SessionFeel.tooHard,
        }, current: 'client-c'),
        isNull,
        reason: 'the card waits for the next result screen',
      );
    });

    test('an unrated earlier session still breaks the run', () {
      expect(
        evaluate(<String, SessionFeel>{
          'a': SessionFeel.tooHard,
          'c': SessionFeel.tooHard,
        }, current: 'client-d'),
        isNull,
      );
    });
  });

  group('RV1-F06 and RV1-F07 post-workout surfaces', () {
    ProviderContainer container({
      required PaywallOfferStore offers,
      required PostWorkoutReminderOfferGate reminder,
      ReviewPromptStore? review,
      bool reviewAskedThisRun = false,
    }) {
      final c = ProviderContainer(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_mockConfig),
          mockBackendProvider.overrideWithValue(_HistoryBackend()),
          themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
          paywallOfferStoreProvider.overrideWithValue(offers),
          postWorkoutReminderOfferGateProvider.overrideWithValue(reminder),
          reviewPromptStoreProvider.overrideWithValue(
            review ?? InMemoryReviewPromptStore(true),
          ),
          if (reviewAskedThisRun)
            reviewPromptControllerProvider.overrideWith(_AskedThisRun.new),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'a summary reopened after a restart shows no second surface',
      () async {
        final offers = InMemoryPaywallOfferStore();
        final firstRun = container(
          offers: offers,
          reminder: _FirstClaimReminderGate(),
        );
        await firstRun.read(sessionControllerProvider.notifier).signIn();
        await firstRun
            .read(paywallOfferControllerProvider.notifier)
            .onConfirmedComplete('summary-1');
        expect(
          firstRun.read(paywallOfferControllerProvider).kind,
          isNull,
          reason: 'the reminder offer took this summary',
        );

        // The app restarts; Home reopens the same summary. The reminder gate
        // no longer claims it (its "shown" flag is persisted).
        final reminder = _FirstClaimReminderGate(claims: false);
        final secondRun = container(offers: offers, reminder: reminder);
        await secondRun.read(sessionControllerProvider.notifier).signIn();
        await secondRun
            .read(paywallOfferControllerProvider.notifier)
            .onConfirmedComplete('summary-1');
        expect(secondRun.read(paywallOfferControllerProvider).kind, isNull);
        expect(reminder.calls, 0);

        // The next summary has its own turn, and rule 3 holds there.
        await secondRun
            .read(paywallOfferControllerProvider.notifier)
            .onConfirmedComplete('summary-2');
        expect(
          secondRun
              .read(paywallOfferControllerProvider)
              .showsOnSummary('summary-2'),
          isTrue,
        );
      },
    );

    test(
      'a review store that cannot be read is never left unawaited',
      () async {
        final review = _FailingReviewPromptStore();
        final reminder = _FirstClaimReminderGate(claims: false);
        final c = container(
          offers: InMemoryPaywallOfferStore(),
          reminder: reminder,
          review: review,
          reviewAskedThisRun: true,
        );
        await c.read(sessionControllerProvider.notifier).signIn();
        await c
            .read(paywallOfferControllerProvider.notifier)
            .onConfirmedComplete('summary-1');
        expect(review.reads, 0, reason: 'asked this run: no store read');
        expect(reminder.calls, 1);
      },
    );

    test(
      'an unreadable review store gives the summary to the review',
      () async {
        final review = _FailingReviewPromptStore();
        final reminder = _FirstClaimReminderGate(claims: false);
        final c = container(
          offers: InMemoryPaywallOfferStore(),
          reminder: reminder,
          review: review,
        );
        await c.read(sessionControllerProvider.notifier).signIn();
        await c
            .read(paywallOfferControllerProvider.notifier)
            .onConfirmedComplete('summary-1');
        expect(review.reads, isPositive);
        expect(reminder.calls, 0);
        expect(c.read(paywallOfferControllerProvider).kind, isNull);
      },
    );
  });

  group('RV1-F08 parked feedback', () {
    test('a document parked while an earlier delivery is in flight is sent '
        'when that delivery ends', () async {
      final clock = ManualWorkoutClock();
      final backend = _HeldFeedbackBackend(clock: () => clock.now());
      final h = WorkoutHarness(backend: backend, clock: clock);
      addTearDown(h.dispose);
      final enrollment = await h.enroll();
      await h.controller.start(
        enrollmentId: enrollment.enrollmentId,
        programDayId: Fixture.dayOne,
        release: await h.release(MockBackend.workoutReleaseOneId),
        contentLocale: 'en',
      );
      await h.settle();
      clock.advance(const Duration(seconds: 60));
      await h.controller.logSet(durationSeconds: 60);
      await h.settle();
      backend.failNextWithKind(
        MockOperation.upsertSessionFeedback,
        AzmErrorKind.network,
      );
      await h.controller.rateFeel(SessionFeel.tooHard);
      await h.settle();
      backend.failNextWithKind(
        MockOperation.upsertSessionFeedback,
        AzmErrorKind.network,
      );
      await h.controller.dismiss();
      await h.controller.parkedDelivery;
      final first = (await h.store.load())!;
      expect(first.dismissed, isTrue);

      // A later summary, parked with its own answer.
      final json =
          jsonDecode(jsonEncode(first.toJson())) as Map<String, dynamic>
            ..['client_session_id'] = 'fix1-later-summary';
      final later = LocalWorkoutSession.fromJson(json).copyWith(
        carriedFeedback: <CarriedFeedback>[
          ...first.carriedFeedback,
          const CarriedFeedback(
            sessionId: 'fix1-later-session',
            answer: FeedbackAnswer(feel: SessionFeel.tooEasy),
          ),
        ],
      );

      // The app restarts; the first document's delivery hangs.
      final restarted = WorkoutHarness.restarted(h);
      addTearDown(restarted.dispose);
      backend.hold = Completer<void>();
      final hold = backend.hold!;
      await restarted.controller.restore();
      final inFlight = restarted.controller.parkedDelivery;
      expect(inFlight, isNotNull);

      // Meanwhile the later document replaces it and asks to be delivered.
      await restarted.store.save(later);
      await restarted.controller.restore();
      hold.complete();
      await inFlight;
      await restarted.controller.parkedDelivery;

      expect(
        backend.feedbackWrites.map((write) => write['session_id']),
        contains('fix1-later-session'),
      );
      expect(restarted.store.isEmpty, isTrue);
    });
  });
}
