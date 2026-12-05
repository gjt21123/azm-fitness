import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_music_controller.dart';
import 'package:azm_app/features/workout/data/music_file_importer.dart';
import 'package:azm_app/features/workout/data/music_library_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'support/e2e_support.dart';

/// MUS1 on the device (awaiting device: DV3): in-workout music on the real
/// `audioplayers` engine and the real SharedPreferences store, contract
/// mocks, in Arabic RTL.
///
///   flutter test integration_test/mus1_workout_music_test.dart -d DEVICE
///
/// The system picker is a separate app, so the import here is the fake
/// picker handing back a copy of a bundled tone in AZM's private storage;
/// the real picker is the handoff's manual device step. The music button
/// opens the empty sheet, the import fills the playlist (stored on the
/// device), play starts the real player, and "Quit" stops it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const sessions = SharedPreferencesWorkoutSessionStore();
  const musicStore = SharedPreferencesMusicLibraryStore();

  testWidgets('MUS1: import, play and stop on quit on the device', (
    tester,
  ) async {
    await sessions.clear();
    await musicStore.write(const WorkoutMusicLibrary());
    final support = await getApplicationSupportDirectory();
    final copy = File('${support.path}/mus1_e2e_go.wav');
    final bytes = await rootBundle.load('assets/audio/go.wav');
    await copy.writeAsBytes(bytes.buffer.asUint8List());
    final importer = FakeMusicFileImporter(
      picks: <List<MusicTrack>>[
        <MusicTrack>[
          MusicTrack(id: 'mus1-e2e', name: 'Go tone', path: copy.path),
        ],
      ],
    );
    final backend = MockBackend();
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
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
        musicFileImporterProvider.overrideWithValue(importer),
      ],
    );
    addTearDown(container.dispose);
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await backend.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    WorkoutMusicState music() => container.read(workoutMusicControllerProvider);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );

    // --- The empty sheet, then the import -----------------------------------
    await tapReliably(
      tester,
      find.byKey(const Key('player-music')),
      until: () =>
          find.byKey(const Key('workout-music-sheet')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('workout-playlist-empty')), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(const Key('workout-music-import')),
      until: () => music().library.tracks.isNotEmpty,
    );
    final stored = await musicStore.read();
    expect(stored?.tracks.single.name, 'Go tone', reason: 'on the device');
    mark('MUS1-IMPORT ${stored?.tracks.length}');

    // --- Play on the real engine, then quit stops it -----------------------
    await tapReliably(
      tester,
      find.byKey(const Key('workout-music-play')),
      until: () => music().isPlaying,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(music().failure, isNull, reason: 'the engine played the copy');
    mark('MUS1-PLAY ${music().playback.name}');
    await tapReliably(
      tester,
      find.byKey(const Key('workout-music-sheet-close')),
      until: () =>
          find.byKey(const Key('workout-music-sheet')).evaluate().isEmpty,
    );
    await container.read(activeWorkoutControllerProvider.notifier).abandon();
    await tester.pumpAndSettle();
    expect(music().playback, MusicPlayback.stopped);
    mark('MUS1-STOP ${music().playback.name}');

    await musicStore.write(const WorkoutMusicLibrary());
    if (await copy.exists()) await copy.delete();
    await sessions.clear();
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
  });
}
