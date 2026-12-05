import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/data/feedback_suggestion_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SEC1 / S19-F05: a sign-out ends this device's custody of the active
/// workout. One bounded flush runs under the outgoing token, then the
/// document and its unsynced queue are dropped, so the next account never
/// resumes or replays them (SEC1-D03).
void main() {
  const accountA = 'sec1-a@example.test';
  const accountB = 'sec1-b@example.test';
  const password = 'password-123';

  late WorkoutHarness h;
  late InMemoryFeedbackSuggestionStore suggestions;

  setUp(() {
    suggestions = InMemoryFeedbackSuggestionStore();
    h = WorkoutHarness(
      overrides: [
        feedbackSuggestionStoreProvider.overrideWithValue(suggestions),
      ],
    );
    h.backend
      ..addConfirmedAccount(accountA, password: password)
      ..addConfirmedAccount(accountB, password: password);
  });
  tearDown(() => h.dispose());

  SessionController session(WorkoutHarness harness) =>
      harness.container.read(sessionControllerProvider.notifier);

  /// Starts a free workout offline and logs one set, so the start and the
  /// set are both queued on the device.
  Future<String> startOfflineWithOneSet() async {
    h.backend.failNextWithKind(
      MockOperation.startFreeWorkout,
      AzmErrorKind.network,
    );
    await h.controller.startFree(
      release: await h.release(FreeWorkoutFixtures.fullBodyAReleaseId),
      contentLocale: 'en',
    );
    await h.settle();
    // Still offline when the set is logged (its flush replays the start).
    h.backend.failNextWithKind(
      MockOperation.startFreeWorkout,
      AzmErrorKind.network,
    );
    await h.controller.logSet(reps: 10);
    await h.settle();
    expect(h.workout!.session.startSynced, isFalse);
    expect(h.workout!.session.hasUnsyncedWork, isTrue);
    expect(h.store.isEmpty, isFalse);
    return h.workout!.clientSessionId;
  }

  test('scenario 1 (shared device): A signs out offline, B signs in; '
      "nothing of A's is resumed or replayed under B", () async {
    await session(h).signInWithPassword(email: accountA, password: password);
    final clientSessionId = await startOfflineWithOneSet();
    await suggestions.markShown('enrolment-of-a', h.clock.now());

    // Still offline at sign-out: the final flush fails too.
    h.backend.failNextWithKind(
      MockOperation.startFreeWorkout,
      AzmErrorKind.network,
    );
    await session(h).signOut();

    expect(h.workout, isNull, reason: 'nothing left in memory');
    expect(h.store.isEmpty, isTrue, reason: 'nothing left on the device');
    expect(suggestions.shown, isEmpty);

    // B signs in in this process, then again after a restart.
    await session(h).signInWithPassword(email: accountB, password: password);
    await h.controller.restore();
    expect(h.workout, isNull);
    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    expect(restarted.workout, isNull);
    await restarted.settle();

    expect(
      await h.backend.fetchSessionByClientId(clientSessionId),
      isNull,
      reason: "A's start was never replayed under B's token",
    );
  });

  test("online at sign-out: A's queue is flushed under A first, then "
      'dropped', () async {
    await session(h).signInWithPassword(email: accountA, password: password);
    final clientSessionId = await startOfflineWithOneSet();

    await session(h).signOut();

    final server = await h.backend.fetchSessionByClientId(clientSessionId);
    expect(server, isNotNull, reason: 'delivered while A was signed in');
    expect(h.workout, isNull);
    expect(h.store.isEmpty, isTrue);
  });

  test('scenario 2 (guest → "sign in to an existing account"): the '
      "guest's unsynced workout does not follow into the account", () async {
    await h.backend.signInAsGuest();
    await session(h).signIn();
    expect(h.container.read(sessionControllerProvider).isGuest, isTrue);
    final clientSessionId = await startOfflineWithOneSet();

    h.backend.failNextWithKind(
      MockOperation.startFreeWorkout,
      AzmErrorKind.network,
    );
    // What `save_progress_sheet.dart` does: sign out, then sign in.
    await session(h).signOut();
    await session(h).signInWithPassword(email: accountA, password: password);

    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    await restarted.settle();
    expect(h.workout, isNull);
    expect(restarted.workout, isNull);
    expect(await h.backend.fetchSessionByClientId(clientSessionId), isNull);
  });

  test('a refused sign-out keeps the session and the workout', () async {
    await session(h).signInWithPassword(email: accountA, password: password);
    h.backend.failNextWithKind(
      MockOperation.startFreeWorkout,
      AzmErrorKind.network,
    );
    await h.controller.startFree(
      release: await h.release(FreeWorkoutFixtures.fullBodyAReleaseId),
      contentLocale: 'en',
    );
    await h.settle();
    h.backend
      ..failNextWithKind(MockOperation.startFreeWorkout, AzmErrorKind.network)
      ..failNextAuth(MockAuthOperation.signOut, AuthFailureReason.network);

    await expectLater(session(h).signOut(), throwsA(isA<AuthFailure>()));

    expect(h.container.read(sessionControllerProvider).isSignedIn, isTrue);
    expect(h.workout, isNotNull);
    expect(h.store.isEmpty, isFalse);
  });

  test('a document found at launch with no session on the device is '
      'dropped, not kept for the next account', () async {
    await session(h).signInWithPassword(email: accountA, password: password);
    final clientSessionId = await startOfflineWithOneSet();
    h.dispose(); // The process dies; the session is gone from the device.

    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore(hasSession: false);

    expect(restarted.workout, isNull);
    expect(restarted.store.isEmpty, isTrue);
    expect(await h.backend.fetchSessionByClientId(clientSessionId), isNull);
  });
}
