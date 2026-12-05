import 'package:azm_app/app/state/home_widget_triggers.dart';
import 'package:azm_app/core/models/metrics.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/application/home_widget_launch.dart';
import 'package:azm_app/features/home/application/home_widget_snapshot.dart';
import 'package:azm_app/features/home/data/home_widget_bridge.dart';
import 'package:azm_app/features/home/presentation/home_week.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_home_widget_bridge.dart';
import '../../support/workout_test_harness.dart';

WorkoutSessionSummary _done(String id, String day) =>
    WorkoutSessionSummary.fromJson(<String, dynamic>{
      'id': 's-$id',
      'client_session_id': id,
      'status': 'completed',
      'started_at': '${day}T08:00:00Z',
      'finished_at': '${day}T08:20:00Z',
      'finished_local_date': day,
    });

/// WID1 (D-055 C46): the snapshot's figures, the channel bridge and the tap
/// rules, without the widget tree.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('snapshot from Home week', () {
    final history = <WorkoutSessionSummary>[
      _done('a', '2026-09-01'),
      _done('b', '2026-09-02'),
      _done('c', '2026-08-29'),
    ];

    test("the server's week when it starts on the chosen day", () {
      const goal = MetricsWeeklyGoal(
        weekStart: '2026-08-31',
        weekEnd: '2026-09-06',
        completedDaysThisWeek: 2,
        weeklyGoalTarget: 4,
      );
      final snapshot = buildHomeWidgetSnapshot(
        week: homeWeekGoal(
          goal: goal,
          history: history,
          today: DateTime(2026, 9, 2),
          firstWeekday: DateTime.monday,
        ),
        streakDays: 2,
        streakDoneToday: true,
        asOf: DateTime(2026, 9, 2),
        languageCode: 'ar',
      );
      expect(snapshot.toMap(), <String, Object?>{
        'v': 1,
        'asOf': '2026-09-02',
        'streakDays': 2,
        'streakDoneToday': true,
        'goalTarget': 4,
        'goalDone': 2,
        'weekStart': '2026-08-31',
        'firstWeekday': DateTime.monday,
        'doneMarks': '0110000',
        'language': 'ar',
      });
    });

    test('a device-only first day counts the history (Sunday week)', () {
      const goal = MetricsWeeklyGoal(
        weekStart: '2026-08-31',
        weekEnd: '2026-09-06',
        completedDaysThisWeek: 2,
        weeklyGoalTarget: 3,
      );
      final snapshot = buildHomeWidgetSnapshot(
        week: homeWeekGoal(
          goal: goal,
          history: history,
          today: DateTime(2026, 9, 2),
          firstWeekday: DateTime.sunday,
        ),
        streakDays: 2,
        streakDoneToday: true,
        asOf: DateTime(2026, 9, 2),
        languageCode: 'en',
      );
      expect(snapshot.weekStart, DateTime(2026, 8, 30));
      expect(snapshot.firstWeekday, DateTime.sunday);
      expect(snapshot.goalDone, 2);
      expect(snapshot.toMap()['doneMarks'], '0011000');
      expect(snapshot.language, 'en');
    });

    test('no goal, or one out of range, is sent as none; other languages '
        'fall back to English', () {
      for (final target in <int?>[null, 0, 8]) {
        final snapshot = buildHomeWidgetSnapshot(
          week: homeWeekGoal(
            goal: MetricsWeeklyGoal(
              weekStart: '2026-08-30',
              weekEnd: '2026-09-05',
              completedDaysThisWeek: 0,
              weeklyGoalTarget: target,
            ),
            history: const <WorkoutSessionSummary>[],
            today: DateTime(2026, 9, 2),
            firstWeekday: DateTime.sunday,
          ),
          streakDays: -1,
          streakDoneToday: false,
          asOf: DateTime(2026, 9, 2),
          languageCode: 'fr',
        );
        expect(snapshot.goalTarget, isNull, reason: '$target');
        expect(snapshot.streakDays, 0);
        expect(snapshot.language, 'en');
      }
    });

    test('PF7 (WID1-F03, PF2-F05): a partial session marks its day like a '
        'completed one; abandoned and active sessions never do', () {
      WorkoutSessionSummary session(String id, String status, String day) =>
          WorkoutSessionSummary.fromJson(<String, dynamic>{
            'id': 's-$id',
            'client_session_id': id,
            'status': status,
            'started_at': '${day}T08:00:00Z',
            'finished_at': '${day}T08:20:00Z',
            'finished_local_date': day,
          });
      final week = homeWeekGoal(
        goal: null,
        history: <WorkoutSessionSummary>[
          session('p', 'partial', '2026-08-31'),
          session('c', 'completed', '2026-09-01'),
          session('x', 'abandoned', '2026-09-02'),
        ],
        today: DateTime(2026, 9, 2),
        firstWeekday: DateTime.sunday,
      );
      expect(week.completedDates, <String>{'2026-08-31', '2026-09-01'});
      expect(week.completed, 2);
      final snapshot = buildHomeWidgetSnapshot(
        week: week,
        streakDays: 2,
        streakDoneToday: false,
        asOf: DateTime(2026, 9, 2),
        languageCode: 'en',
      );
      expect(snapshot.toMap()['doneMarks'], '0110000');
      expect(snapshot.goalDone, 2);
    });
  });

  group('MethodChannelHomeWidgetBridge', () {
    const channel = MethodChannel('com.azm.fit/home_widget.test');
    late List<MethodCall> sent;
    late Object? Function(MethodCall call) answer;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    setUp(() {
      sent = <MethodCall>[];
      answer = (_) => null;
      messenger.setMockMethodCallHandler(channel, (call) async {
        sent.add(call);
        return answer(call);
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    HomeWidgetSnapshot snapshot(int streak) => HomeWidgetSnapshot(
      asOf: DateTime(2026, 9, 2),
      streakDays: streak,
      streakDoneToday: true,
      goalTarget: 4,
      goalDone: 1,
      weekStart: DateTime(2026, 8, 30),
      firstWeekday: DateTime.sunday,
      doneMarks: const <bool>[false, false, false, true, false, false, false],
      language: 'en',
    );

    test('writes the flat map once, clears, then writes again', () async {
      final bridge = MethodChannelHomeWidgetBridge(channel: channel);
      await bridge.write(snapshot(1));
      await bridge.write(snapshot(1));
      await bridge.write(snapshot(2));
      await bridge.clear();
      await bridge.write(snapshot(2));
      expect(sent.map((call) => call.method), <String>[
        'write',
        'write',
        'clear',
        'write',
      ]);
      expect(sent.first.arguments, snapshot(1).toMap());
    });

    test('a refused or missing channel throws nothing', () async {
      answer = (_) => throw PlatformException(code: 'invalid_snapshot');
      final bridge = MethodChannelHomeWidgetBridge(channel: channel);
      await bridge.write(snapshot(1));
      await bridge.clear();
      expect(await bridge.takeLaunchTarget(), isNull);
      // A refused write is not remembered: the next one is sent.
      answer = (_) => null;
      await bridge.write(snapshot(1));
      expect(sent.last.method, 'write');
    });

    test('launch targets: only the two known names', () async {
      final bridge = MethodChannelHomeWidgetBridge(channel: channel);
      answer = (_) => 'streak';
      expect(await bridge.takeLaunchTarget(), HomeWidgetTarget.streak);
      answer = (_) => 'settings';
      expect(await bridge.takeLaunchTarget(), isNull);

      final taps = <HomeWidgetTarget>[];
      final subscription = bridge.launches.listen(taps.add);
      addTearDown(subscription.cancel);
      for (final name in <String>['home', 'nope', 'streak']) {
        await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('launch', name),
          ),
          (_) {},
        );
      }
      await Future<void>.delayed(Duration.zero);
      expect(taps, <HomeWidgetTarget>[
        HomeWidgetTarget.home,
        HomeWidgetTarget.streak,
      ]);
    });
  });

  group('HomeWidgetLaunches', () {
    late FakeHomeWidgetBridge bridge;
    late bool ready;
    late bool running;
    late List<bool> requests;
    late int homes;

    HomeWidgetLaunches launches() => HomeWidgetLaunches(
      bridge: bridge,
      sessionReady: () => ready,
      workoutRunning: () => running,
      requestStreak: requests.add,
      goHome: () => homes++,
    );

    setUp(() {
      bridge = FakeHomeWidgetBridge();
      ready = true;
      running = false;
      requests = <bool>[];
      homes = 0;
    });

    test('app running: Home, and the streak screen for the streak widget', () {
      final subject = launches();
      subject.handle(HomeWidgetTarget.streak);
      subject.handle(HomeWidgetTarget.home);
      expect(requests, <bool>[true, false]);
      expect(homes, 2);
    });

    test('before sign-in or onboarding the gates keep their screen', () {
      ready = false;
      launches().handle(HomeWidgetTarget.streak);
      expect(requests, <bool>[true]);
      expect(homes, 0);
    });

    test('a running workout keeps the player; no streak screen later', () {
      running = true;
      launches().handle(HomeWidgetTarget.streak);
      expect(requests, <bool>[false]);
      expect(homes, 0);
    });

    test('cold start: the tap is taken once and only asks for the streak '
        'screen; the router picks the first screen', () async {
      bridge.launchTarget = HomeWidgetTarget.streak;
      final subject = launches();
      await subject.start();
      await subject.start();
      expect(requests, <bool>[true]);
      expect(homes, 0);

      bridge.tap(HomeWidgetTarget.home);
      await Future<void>.delayed(Duration.zero);
      expect(requests, <bool>[true, false]);
      expect(homes, 1);
      subject.dispose();
    });
  });

  test('sign-out clears the snapshot and a pending streak tap', () async {
    final h = WorkoutHarness();
    addTearDown(h.dispose);
    final hook = Provider<void>((ref) => watchHomeWidgetTriggers(ref));
    h.container.read(hook);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    h.container.read(homeWidgetStreakRequestProvider.notifier).state = true;

    await h.container.read(sessionControllerProvider.notifier).signOut();
    expect(h.homeWidget.calls, <Object>['clear']);
    expect(h.container.read(homeWidgetStreakRequestProvider), isFalse);
  });
}
