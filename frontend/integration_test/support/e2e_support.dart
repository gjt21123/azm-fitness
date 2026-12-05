import 'dart:io';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Support for the S15 end-to-end runs against the development project on
/// the `azm_api35` emulator.
///
/// The build must carry `--dart-define-from-file=config/development.json`
/// plus the synthetic user's credentials as `AZM_E2E_EMAIL` and
/// `AZM_E2E_PASSWORD`; the user is created by SQL before the run and deleted
/// afterwards, and its password never enters the repository. On a mock
/// build these tests fail fast instead of pretending.
class E2eEnv {
  const E2eEnv._({required this.email, required this.password});

  factory E2eEnv.fromEnvironment() {
    const email = String.fromEnvironment('AZM_E2E_EMAIL');
    const password = String.fromEnvironment('AZM_E2E_PASSWORD');
    if (email.isEmpty || password.isEmpty) {
      fail('AZM_E2E_EMAIL and AZM_E2E_PASSWORD must be passed as dart-defines');
    }
    return const E2eEnv._(email: email, password: password);
  }

  final String email;
  final String password;

  /// The value the host passes to a later phase so it can prove the session
  /// it restores is the one the earlier phase left on the device.
  static const String expectedSession = String.fromEnvironment(
    'AZM_E2E_EXPECT_SESSION',
  );

  /// When true, [signInAndOnboard] must find a restored session and is
  /// forbidden from falling back to the password grant.
  ///
  /// The fallback is precisely what hid DEF-04: every S15 phase that
  /// "restored" a session actually signed in again, so the suite stayed
  /// green while the shipped app sent the user to `/auth` on every relaunch.
  static const bool expectRestored = bool.fromEnvironment(
    'AZM_E2E_EXPECT_RESTORED',
  );
}

/// Initialises Supabase exactly as `bootstrap.dart` does and returns the
/// container the app runs on.
Future<ProviderContainer> bootstrapForE2e() async {
  final config = AppConfig.fromEnvironment();
  if (config.usesMocks) {
    fail('this run needs --dart-define-from-file=config/development.json');
  }
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
  );
  return ProviderContainer(
    overrides: <Override>[
      appConfigProvider.overrideWithValue(config),
      // SR1: the S15 runs were written before the "get ready" countdown;
      // their timings start on the first set.
      getReadySecondsProvider.overrideWithValue(0),
    ],
  );
}

/// Signs the synthetic user in (password grant) unless a session was
/// restored, then completes onboarding through the client's own write
/// sequence when the profile is not onboarded yet.
Future<void> signInAndOnboard(ProviderContainer container, E2eEnv env) async {
  final session = container.read(sessionControllerProvider.notifier);
  // No `signedIn:` override: the backend is asked, exactly as
  // `bootstrap.dart` asks it, so this helper exercises the real restore.
  await session.restore();
  if (!container.read(sessionControllerProvider).isSignedIn) {
    expect(
      E2eEnv.expectRestored,
      isFalse,
      reason:
          'AZM_E2E_EXPECT_RESTORED was set, so a session had to be restored '
          'from the device store; falling back to the password grant here '
          'is what masked DEF-04',
    );
    await session.signInWithPassword(email: env.email, password: env.password);
  }
  expect(container.read(sessionControllerProvider).isSignedIn, isTrue);

  if (!container.read(sessionControllerProvider).isOnboarded) {
    final AzmBackend backend = container.read(backendProvider);
    await backend.upsertProfilePreferences(
      locale: 'ar',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1800,
      displayName: 'S15 E2E',
    );
    final goals = await backend.fetchGoals(locale: 'ar');
    await backend.replaceUserGoals(<String>[goals.first.id]);
    await backend.replaceUserEquipment(const <String>[]);
    final documents = await backend.fetchCurrentLegalDocuments(locale: 'ar');
    await backend.insertConsents(
      documents.map((document) => document.id).toList(),
    );
    await backend.completeOnboarding();
    await session.refreshProfile();
  }
  expect(container.read(sessionControllerProvider).isOnboarded, isTrue);
}

/// A line the host greps in the test output / logcat.
void mark(String message) {
  // ignore: avoid_print
  print('AZM-E2E:$message');
}

/// The host drives the network and the "elsewhere" writes between steps.
/// The device asks for a stage with [mark] (`WAIT <stage>`), the host acts
/// and answers with `adb shell setprop debug.azm.e2e <stage>`, which the
/// device polls through `getprop`. Nothing here touches the network.
Future<void> waitForStage(
  String stage, {
  Duration timeout = const Duration(minutes: 12),
}) async {
  mark('WAIT $stage');
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    final result = await Process.run('/system/bin/getprop', <String>[
      'debug.azm.e2e',
    ]);
    if (result.stdout.toString().trim() == stage) {
      mark('STAGE $stage');
      return;
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  fail('the host never set stage "$stage"');
}

/// Taps [finder] the way a user would and proves it landed.
///
/// On the emulator the software keyboard that a text field raises moves the
/// layout between the scroll and the tap, so a single `tap()` can land on
/// the surface behind the button (seen twice in S15 as "would not hit test on
/// the specified widget"). The field is unfocused first, the widget scrolled
/// into view, and when [until] is given the tap is repeated until its effect
/// is observable; a tap that never takes effect fails the test instead of
/// silently continuing.
Future<void> tapReliably(
  WidgetTester tester,
  Finder finder, {
  bool Function()? until,
  int attempts = 4,
}) async {
  for (var attempt = 1; attempt <= attempts; attempt++) {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder, warnIfMissed: false);
    await tester.pumpAndSettle();
    if (until == null) return;
    for (var i = 0; i < 8 && !until(); i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    if (until()) return;
    mark('TAP retry $attempt on $finder');
  }
  fail('the tap on $finder had no effect after $attempts attempts');
}

/// SF3b: moves a player stepper (`player-primary` or `player-load`) to
/// [target] with its −/+ buttons; the player has no text input.
Future<void> setStepper(WidgetTester tester, String prefix, num target) async {
  for (var i = 0; i < 300; i++) {
    final shown = tester.widget<Text>(find.byKey(Key('$prefix-value'))).data!;
    final current = num.parse(shown);
    if (current == target) return;
    final button = find.byKey(
      Key('$prefix-${current < target ? 'increase' : 'decrease'}'),
    );
    await tester.ensureVisible(button);
    await tester.tap(button, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('$prefix never reached $target');
}

/// Pumps real time until [condition] holds.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String reason,
  Duration timeout = const Duration(seconds: 90),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('timed out waiting for: $reason');
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pump();
}

/// RP4: Discover is one tall scrolling page (d067/d068); a section below
/// the fold (the "all free workouts" banner, Body focus, the exercise
/// library) is scrolled into view before it is tapped. `ensureVisible`
/// cannot reach a lazy list item that has not been built yet.
Future<void> revealInDiscover(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('discover-content')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}
