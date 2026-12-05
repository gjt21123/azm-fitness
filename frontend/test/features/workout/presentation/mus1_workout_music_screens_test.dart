import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_music_controller.dart';
import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// MUS1 (D-048): in-workout music through the real router and the mocks —
/// the player's music button and sheet, the empty playlist, an import
/// through the (fake) system picker, play/pause/next, the settings sheet's
/// music card, and the music stopping when the workout ends or is
/// abandoned.
void main() {
  late WorkoutHarness h;

  const a = MusicTrack(id: 'a', name: 'Alpha', path: '/music/a.mp3');
  const b = MusicTrack(id: 'b', name: 'Bravo', path: '/music/b.mp3');

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  WorkoutMusicState music() => h.container.read(workoutMusicControllerProvider);

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openPreview(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    await h.enroll();
    await pumpApp(tester, locale);
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
  }

  Future<void> startDayTwo(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    await openPreview(tester, locale: locale);
    await tap(tester, 'workout-start');
  }

  testWidgets('the music button opens the sheet; the playlist starts empty '
      'and the controls are off', (tester) async {
    await startDayTwo(tester);
    expect(h.music.calls, isEmpty, reason: 'AZM ships no music');
    await tap(tester, 'player-music');
    expect(find.byKey(const Key('workout-music-sheet')), findsOneWidget);
    expect(h.workout!.phase, WorkoutPhase.paused);
    expect(find.byKey(const Key('workout-music-empty')), findsOneWidget);
    expect(find.byKey(const Key('workout-playlist-empty')), findsOneWidget);
    expect(find.text('No music yet'), findsNWidgets(2));
    final play = tester.widget<IconButton>(
      find.byKey(const Key('workout-music-play')),
    );
    expect(play.onPressed, isNull);
    await tap(tester, 'workout-music-sheet-done');
    expect(find.byKey(const Key('workout-music-sheet')), findsNothing);
    expect(h.workout!.phase, WorkoutPhase.activeWork);
    await h.settle();
    h.dispose();
  });

  testWidgets('import through the picker, play, next, pause; a failed '
      'import says so', (tester) async {
    await startDayTwo(tester);
    await tap(tester, 'player-music');
    h.musicImporter.failWith = StateError('picker');
    await tap(tester, 'workout-music-import');
    expect(find.byKey(const Key('workout-music-failure')), findsOneWidget);
    expect(music().library.tracks, isEmpty);

    h.musicImporter.picks.add(<MusicTrack>[a, b]);
    await tap(tester, 'workout-music-import');
    expect(find.byKey(const Key('workout-music-failure')), findsNothing);
    expect(find.text('Alpha'), findsNWidgets(2), reason: 'card and row');
    expect(find.text('Bravo'), findsOneWidget);
    expect(h.musicStore.value?.tracks, <MusicTrack>[a, b]);

    await tap(tester, 'workout-music-play');
    expect(h.music.calls, <String>['play:a']);
    expect(find.byTooltip('Pause music'), findsOneWidget);
    await tap(tester, 'workout-music-next');
    expect(h.music.calls.last, 'play:b');
    await tap(tester, 'workout-music-play');
    expect(h.music.calls.last, 'pause');

    await tap(tester, 'workout-music-remove-a');
    expect(h.musicImporter.deleted, <MusicTrack>[a]);
    expect(find.text('Alpha'), findsNothing);
    await tap(tester, 'workout-music-sheet-close');
    await h.settle();
    h.dispose();
  });

  testWidgets('a stored playlist starts with the player and stops when the '
      'workout is abandoned', (tester) async {
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a, b]);
    await startDayTwo(tester);
    expect(h.music.calls, <String>['play:a']);
    expect(music().isPlaying, isTrue);
    await tap(tester, 'player-abandon');
    await tap(tester, 'quit-later');
    await tap(tester, 'feedback-quit-skip');
    await h.settle();
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.abandoned);
    expect(h.music.calls.last, 'stop');
    expect(music().playback, MusicPlayback.stopped);
    h.dispose();
  });

  testWidgets('the music stops when the workout is completed', (tester) async {
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a]);
    await startDayTwo(tester);
    expect(music().isPlaying, isTrue);
    // The first set is worked (a workout with no set done is abandoned).
    for (var i = 0; i < 60; i++) {
      h.clock.advance(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      final step = h.workout?.currentStep;
      if (step == null || !h.workout!.isRunning) break;
      if (step.isRest) {
        h.controller.skipRest();
      } else {
        await h.controller.skipExercise();
      }
      await tester.pumpAndSettle();
    }
    await h.settle();
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.completed);
    expect(h.music.calls, <String>['play:a', 'stop']);
    h.dispose();
  });

  testWidgets('leaving the player for later stops the music', (tester) async {
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a]);
    await startDayTwo(tester);
    await tap(tester, 'player-abandon');
    await tap(tester, 'quit-later');
    await tap(tester, 'feedback-quit-just_looking');
    await tester.pumpAndSettle();
    expect(h.workout!.phase, WorkoutPhase.paused);
    expect(h.music.calls.last, 'stop');
    await h.settle();
    h.dispose();
  });

  testWidgets('music off: the player stays silent', (tester) async {
    h.musicStore.value = const WorkoutMusicLibrary(
      enabled: false,
      tracks: <MusicTrack>[a],
    );
    await startDayTwo(tester);
    expect(h.music.calls, isEmpty);
    await h.settle();
    h.dispose();
  });

  testWidgets('PF3 (p033): the preview sheet has the transport and '
      'repeat; closing it outside a workout stops the music', (tester) async {
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a]);
    await openPreview(tester);
    await tap(tester, 'workout-preview-settings');
    expect(find.byKey(const Key('workout-music-card')), findsOneWidget);
    expect(find.byKey(const Key('workout-music-play')), findsOneWidget);
    await tap(tester, 'workout-music-repeat');
    expect(h.musicStore.value?.repeat, MusicRepeat.one);
    await tap(tester, 'workout-music-other-apps');
    expect(h.musicStore.value?.mixWithOthers, isTrue);
    expect(h.music.mix, isTrue);
    await tap(tester, 'workout-music-play');
    expect(h.music.calls, <String>['play:${a.id}']);
    await tap(tester, 'workout-settings-sheet-close');
    expect(h.music.calls.last, 'stop');
    // The switch alone never starts music outside the player.
    await tap(tester, 'workout-preview-settings');
    await tap(tester, 'workout-music-switch');
    await tap(tester, 'workout-music-switch');
    expect(h.music.calls.where((c) => c.startsWith('play')), hasLength(1));
    await tap(tester, 'workout-music-playlist');
    expect(find.byKey(const Key('workout-playlist-sheet')), findsOneWidget);
    h.dispose();
  });

  testWidgets('the player\'s settings sheet has the full music card', (
    tester,
  ) async {
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a]);
    await startDayTwo(tester);
    await tap(tester, 'player-settings');
    expect(find.byKey(const Key('workout-music-card')), findsOneWidget);
    expect(find.byKey(const Key('workout-music-play')), findsOneWidget);
    await tap(tester, 'workout-settings-sheet-close');
    await h.settle();
    h.dispose();
  });

  testWidgets('Arabic (RTL): the sheet reads right to left with Arabic copy', (
    tester,
  ) async {
    await startDayTwo(tester, locale: AzmLocales.arabic);
    await tap(tester, 'player-music');
    final sheet = find.byKey(const Key('workout-music-sheet'));
    expect(sheet, findsOneWidget);
    expect(Directionality.of(tester.element(sheet)), TextDirection.rtl);
    expect(find.text('قائمة التشغيل القادمة'), findsOneWidget);
    expect(find.text('استيراد'), findsOneWidget);
    expect(find.text('لا موسيقى بعد'), findsNWidgets(2));
    // Previous sits at the start (the right) of next.
    final previous = tester.getCenter(
      find.byKey(const Key('workout-music-previous')),
    );
    final next = tester.getCenter(find.byKey(const Key('workout-music-next')));
    expect(previous.dx, greaterThan(next.dx));
    expect(tester.takeException(), isNull);
    await tap(tester, 'workout-music-sheet-close');
    await h.settle();
    h.dispose();
  });

  testWidgets('the sheet meets the tap-target and label guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    h.musicStore.value = const WorkoutMusicLibrary(tracks: <MusicTrack>[a]);
    await startDayTwo(tester);
    await tap(tester, 'player-music');
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tap(tester, 'workout-music-sheet-close');
    await h.settle();
    handle.dispose();
    h.dispose();
  });
}
