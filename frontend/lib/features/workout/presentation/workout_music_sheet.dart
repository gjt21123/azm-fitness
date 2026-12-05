import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../application/active_workout_controller.dart';
import '../application/workout_music_controller.dart';
import '../domain/workout_music.dart';

// ---------------------------------------------------------------------------
// MUS1 (D-048): the 1.8.0 music card (`p095`, the top card of the workout
// settings sheet), its "Up next" playlist (`p039`) and the player's music
// sheet. AZM ships no music: the playlist starts empty and fills from the
// system file picker (audio only). Everything stays on the device.
// ---------------------------------------------------------------------------

/// The player's music button and, PF3, Workout settings' "Music" row
/// (`p118`): the music card over the playlist on the page grey, with the
/// title, the round close button and "Done".
Future<void> showWorkoutMusicSheet(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await _showMusicSheet<void>(
    context,
    onPage: true,
    builder: (context) => const _WorkoutMusicSheet(),
  );
  stopMusicOutsideWorkout(container);
}

/// PF3-D04: the card's transport now shows outside the player too (`p033`
/// from the preview), as a listen inside the sheet: when a sheet closes and
/// no workout is running, the music stops, so it never plays on in the
/// background of the app.
void stopMusicOutsideWorkout(ProviderContainer container) {
  final workout = container.read(activeWorkoutControllerProvider);
  if (workout != null && workout.isRunning) return;
  unawaited(
    container.read(workoutMusicControllerProvider.notifier).stopForWorkout(),
  );
}

/// The card's playlist button (`p039`): the playlist on a white sheet.
Future<void> showWorkoutPlaylistSheet(BuildContext context) {
  return _showMusicSheet<void>(
    context,
    builder: (context) => const SingleChildScrollView(
      key: Key('workout-playlist-sheet'),
      child: WorkoutPlaylist(),
    ),
  );
}

Future<T?> _showMusicSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool onPage = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: onPage
        ? Theme.of(context).scaffoldBackgroundColor
        : context.azmSurfaces.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: SafeArea(top: false, child: builder(context)),
    ),
  );
}

class _WorkoutMusicSheet extends StatelessWidget {
  const _WorkoutMusicSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final close = Navigator.of(context).pop;
    final surfaces = context.azmSurfaces;
    return Column(
      key: const Key('workout-music-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(21, 21, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.mus1Music,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ),
              IconButton(
                key: const Key('workout-music-sheet-close'),
                tooltip: l10n.rp3bSettingsClose,
                onPressed: close,
                style: IconButton.styleFrom(
                  backgroundColor: surfaces.surfaceMuted,
                  foregroundColor: surfaces.mutedText,
                  fixedSize: const Size.square(32),
                  minimumSize: const Size.square(32),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: <Widget>[
              const WorkoutMusicCard(transport: true),
              Material(
                color: surfaces.card,
                borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
                clipBehavior: Clip.antiAlias,
                child: const WorkoutPlaylist(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(21, 8, 21, 13),
          child: AzmPrimaryButton(
            key: const Key('workout-music-sheet-done'),
            label: l10n.rp3bSettingsDone,
            onPressed: close,
          ),
        ),
      ],
    );
  }
}

/// `p095`'s music card: "Music" with its switch, the current track on a
/// round disc, the transport row (playlist, previous, the 64 dp round
/// play/pause, next, and PF3's repeat button at the end), the volume slider
/// between a low and a high speaker, and PF3's "Play sound from other
/// apps" switch.
///
/// [transport] false leaves out play, previous, next and repeat; since PF3
/// every sheet shows them (`p033`), and a sheet closed outside a workout
/// stops the music ([stopMusicOutsideWorkout]). [onOpenPlaylist] adds the
/// playlist button (`p039`).
class WorkoutMusicCard extends ConsumerWidget {
  const WorkoutMusicCard({
    this.transport = true,
    this.onOpenPlaylist,
    super.key,
  });

  final bool transport;
  final VoidCallback? onOpenPlaylist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final music = ref.watch(workoutMusicControllerProvider);
    final controller = ref.read(workoutMusicControllerProvider.notifier);
    final library = music.library;
    final track = library.current;
    final enabled = library.enabled;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final canPlay = enabled && track != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        key: const Key('workout-music-card'),
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(21, 8, 13, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MergeSemantics(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.mus1Music,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    Switch(
                      key: const Key('workout-music-switch'),
                      value: enabled,
                      onChanged: (value) => unawaited(
                        controller.setEnabled(
                          value,
                          // Mid-workout only: a switch never starts music
                          // outside the player.
                          playNow:
                              ref
                                  .read(activeWorkoutControllerProvider)
                                  ?.isRunning ??
                              false,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (!music.restored)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 28,
                      child: CircularProgressIndicator(
                        key: const Key('workout-music-loading'),
                        semanticsLabel: l10n.mus1Loading,
                        strokeWidth: 3,
                      ),
                    ),
                  ),
                )
              else if (track == null)
                _EmptyPlaylist(compact: true)
              else
                _TrackRow(
                  key: const Key('workout-music-current'),
                  track: track,
                  large: true,
                  dimmed: !enabled,
                ),
              if (music.failure == MusicFailure.playbackFailed)
                const _FailureLine(failure: MusicFailure.playbackFailed),
              if (transport || onOpenPlaylist != null) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    if (onOpenPlaylist != null)
                      IconButton(
                        key: const Key('workout-music-playlist'),
                        tooltip: l10n.mus1Playlist,
                        onPressed: onOpenPlaylist,
                        icon: const Icon(Icons.queue_music),
                      )
                    else
                      const SizedBox(width: 48),
                    const Spacer(),
                    if (transport) ...<Widget>[
                      IconButton(
                        key: const Key('workout-music-previous'),
                        tooltip: l10n.mus1Previous,
                        iconSize: 32,
                        onPressed: canPlay
                            ? () => unawaited(controller.previous())
                            : null,
                        icon: Icon(rtl ? Icons.skip_next : Icons.skip_previous),
                      ),
                      const SizedBox(width: 16),
                      IconButton.filled(
                        key: const Key('workout-music-play'),
                        tooltip: music.isPlaying
                            ? l10n.mus1Pause
                            : l10n.mus1Play,
                        onPressed: canPlay
                            ? () => unawaited(controller.togglePlay())
                            : null,
                        style: IconButton.styleFrom(
                          backgroundColor: AzmTokens.action,
                          foregroundColor: AzmTokens.surface,
                          fixedSize: const Size.square(64),
                        ),
                        iconSize: 36,
                        icon: Icon(
                          music.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        key: const Key('workout-music-next'),
                        tooltip: l10n.mus1Next,
                        iconSize: 32,
                        onPressed: canPlay
                            ? () => unawaited(controller.next())
                            : null,
                        icon: Icon(rtl ? Icons.skip_previous : Icons.skip_next),
                      ),
                    ],
                    const Spacer(),
                    if (transport)
                      IconButton(
                        key: const Key('workout-music-repeat'),
                        tooltip: switch (library.repeat) {
                          MusicRepeat.all => l10n.pf3MusicRepeatAll,
                          MusicRepeat.one => l10n.pf3MusicRepeatOne,
                          MusicRepeat.shuffle => l10n.pf3MusicShuffle,
                        },
                        onPressed: enabled
                            ? () => unawaited(controller.cycleRepeat())
                            : null,
                        icon: Icon(switch (library.repeat) {
                          MusicRepeat.all => Icons.repeat,
                          MusicRepeat.one => Icons.repeat_one,
                          MusicRepeat.shuffle => Icons.shuffle,
                        }),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(Icons.volume_mute, color: surfaces.mutedText),
                  ),
                  Expanded(
                    child: Slider(
                      key: const Key('workout-music-volume'),
                      value: library.volume,
                      semanticFormatterCallback: (value) =>
                          '${(value * 100).round()}%',
                      label: l10n.mus1Volume,
                      onChanged: enabled ? controller.previewVolume : null,
                      onChangeEnd: enabled
                          ? (value) => unawaited(controller.setVolume(value))
                          : null,
                    ),
                  ),
                  ExcludeSemantics(
                    child: Icon(Icons.volume_up, color: surfaces.mutedText),
                  ),
                ],
              ),
              // PF3 (`p033` "Play sound from other apps"): a switch, so
              // its state is visible (PF3-D06).
              MergeSemantics(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            l10n.pf3MusicOtherApps,
                            style: theme.textTheme.bodyMedium,
                          ),
                          Text(
                            l10n.pf3MusicOtherAppsHint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      key: const Key('workout-music-other-apps'),
                      value: library.mixWithOthers,
                      onChanged: (value) =>
                          unawaited(controller.setMixWithOthers(value)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `p039`'s "Up next": the title with the blue "Import" pill, then one row
/// per track (the playing one in the accent colour, each with a remove
/// button), or the empty state while the list is empty.
class WorkoutPlaylist extends ConsumerWidget {
  const WorkoutPlaylist({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final music = ref.watch(workoutMusicControllerProvider);
    final controller = ref.read(workoutMusicControllerProvider.notifier);
    final tracks = music.library.tracks;
    return Column(
      key: const Key('workout-playlist'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(21, 16, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.mus1UpNext,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ),
              FilledButton(
                key: const Key('workout-music-import'),
                onPressed: music.importing
                    ? null
                    : () => unawaited(controller.importTracks()),
                style: FilledButton.styleFrom(
                  backgroundColor: AzmTokens.action,
                  foregroundColor: AzmTokens.surface,
                  minimumSize: const Size(48, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: music.importing
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(l10n.mus1Importing),
                        ],
                      )
                    : Text(l10n.mus1Import),
              ),
            ],
          ),
        ),
        if (music.failure == MusicFailure.importFailed)
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(21, 0, 21, 8),
            child: _FailureLine(failure: MusicFailure.importFailed),
          ),
        if (!music.restored)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(
                semanticsLabel: l10n.mus1Loading,
              ),
            ),
          )
        else if (tracks.isEmpty)
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(21, 8, 21, 24),
            child: _EmptyPlaylist(compact: false),
          )
        else
          for (var i = 0; i < tracks.length; i++)
            _PlaylistRow(
              track: tracks[i],
              current: i == music.library.currentIndex,
              playing: i == music.library.currentIndex && music.isPlaying,
              onTap: () => unawaited(controller.playTrack(i)),
              onRemove: () => unawaited(controller.remove(tracks[i].id)),
            ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.track,
    required this.current,
    required this.playing,
    required this.onTap,
    required this.onRemove,
  });

  final MusicTrack track;
  final bool current;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return InkWell(
      key: Key('workout-music-track-${track.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(21, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                selected: current,
                button: true,
                value: playing ? l10n.mus1NowPlaying : null,
                child: _TrackRow(track: track, large: false, accent: current),
              ),
            ),
            IconButton(
              key: Key('workout-music-remove-${track.id}'),
              tooltip: l10n.mus1Remove(track.name),
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

/// A track: the round disc with a note (AZM reads no album art) beside the
/// name and "From your phone".
class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.large,
    this.accent = false,
    this.dimmed = false,
    super.key,
  });

  final MusicTrack track;
  final bool large;
  final bool accent;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final disc = large ? 64.0 : 48.0;
    final nameStyle =
        (large ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)
            ?.copyWith(
              fontWeight: FontWeight.w700,
              color: accent
                  ? AzmTokens.action
                  : (dimmed ? surfaces.mutedText : null),
            );
    return Row(
      children: <Widget>[
        ExcludeSemantics(
          child: Container(
            width: disc,
            height: disc,
            decoration: BoxDecoration(
              color: surfaces.surfaceMuted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.music_note,
              color: accent ? AzmTokens.action : surfaces.mutedText,
              size: disc * 0.5,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                track.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
              Text(
                l10n.mus1TrackSource,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: surfaces.mutedText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyPlaylist extends StatelessWidget {
  const _EmptyPlaylist({required this.compact});

  /// The card's short form; the playlist adds the explanation.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Row(
      key: Key(compact ? 'workout-music-empty' : 'workout-playlist-empty'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: Container(
            width: compact ? 64 : 48,
            height: compact ? 64 : 48,
            decoration: BoxDecoration(
              color: surfaces.surfaceMuted,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.library_music_outlined,
              color: surfaces.mutedText,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.mus1EmptyTitle,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                compact ? l10n.mus1EmptyHint : l10n.mus1EmptyBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: surfaces.mutedText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FailureLine extends StatelessWidget {
  const _FailureLine({required this.failure});

  final MusicFailure failure;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(
          key: const Key('workout-music-failure'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, size: 20, color: theme.colorScheme.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                switch (failure) {
                  MusicFailure.importFailed => l10n.mus1ImportFailed,
                  MusicFailure.playbackFailed => l10n.mus1PlaybackFailed,
                },
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
