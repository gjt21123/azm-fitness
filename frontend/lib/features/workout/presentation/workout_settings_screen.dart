import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/media/media_variant.dart';
import '../../../core/ui/azm_list_row.dart';
import '../../profile/application/device_profile.dart';
import '../../programs/presentation/restart_progress_sheet.dart';
import '../application/workout_music_controller.dart';
import '../application/workout_preferences.dart';
import 'workout_music_sheet.dart';
import 'workout_settings_sheet.dart';

/// Opens the workout settings from the settings list (RP3: one row there).
/// A pushed page on the root navigator, over the shell and its bar (DR3),
/// so the router needs no new route.
Future<void> openWorkoutSettings(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => const WorkoutSettingsScreen(),
      settings: const RouteSettings(name: 'workout-settings'),
    ),
  );
}

/// The reference's "Workout Settings" (d079, F23; 1.8.0 `p118`) on AZM's
/// settings rows: "Gender" (a page with the gender and the birth year,
/// `p119`, read from and written to [deviceProfileControllerProvider]), the
/// rest timer (its "Default" | "Custom" tabs and "Enable rest", `p036`), the
/// get-ready timer (3–15 s, `p037`) and "Sound options" (`p120`). Stored on
/// this device only and applied from the next rest and the next "get
/// ready".
///
/// PF3 (`p118`/`p135`): the reference's order with its "Music" row (on/off,
/// opening the MUS1 music sheet) and its "Restart progress" row (RFC-0010
/// §F.4, the one [showRestartProgressSheet]). "Keep screen on" left this
/// page: it is in General settings only (PAR1-Q15, D-056).
class WorkoutSettingsScreen extends ConsumerWidget {
  const WorkoutSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final settings = ref.watch(workoutSettingsControllerProvider);
    final music = ref.watch(
      workoutMusicControllerProvider.select((m) => m.library.enabled),
    );
    final surfaces = context.azmSurfaces;
    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        title: Text(l10n.rp3SettingsTitle),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('workout-settings'),
          children: <Widget>[
            AzmListRow(
              key: const Key('workout-settings-gender'),
              icon: Icons.person,
              title: l10n.rp5SettingsGender,
              showDivider: false,
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const WorkoutProfileScreen(),
                  settings: const RouteSettings(name: 'workout-profile'),
                ),
              ),
            ),
            AzmListRow(
              key: const Key('workout-settings-music'),
              icon: Icons.music_note_outlined,
              title: l10n.mus1Music,
              value: music ? l10n.pf3SettingOn : l10n.pf3SettingOff,
              onTap: () => showWorkoutMusicSheet(context),
            ),
            LayoutBuilder(
              builder: (context, constraints) => AzmListRow(
                key: const Key('workout-settings-rest'),
                // p135: 63.19 dp title pitch. Seven dp around the 48 dp
                // info target plus the divider keeps this row at 63 dp.
                verticalPadding: 7,
                icon: Icons.free_breakfast_outlined,
                title: l10n.rp3bRestTimer,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // Let a long duration wrap while leaving room for the
                    // title, the independent help target and the chevron.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth / 3,
                      ),
                      child: Text(
                        restTimerValue(l10n, settings),
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: surfaces.accent),
                      ),
                    ),
                    IconButton(
                      key: const Key('workout-settings-rest-info'),
                      tooltip: l10n.cw1bExerciseInfo(l10n.rp3bRestTimer),
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      onPressed: () => _showRestHelp(context),
                      icon: const Icon(Icons.info_outline, size: 20),
                    ),
                    Icon(Icons.chevron_right, color: surfaces.mutedText),
                  ],
                ),
                onTap: () => showRestTimerSheet(context),
              ),
            ),
            AzmListRow(
              key: const Key('workout-settings-countdown'),
              icon: Icons.history,
              title: l10n.rp3bGetReadyTimer,
              value: l10n.rp3SecondsValue(settings.getReadySeconds),
              onTap: () => showGetReadyTimerSheet(context),
            ),
            AzmListRow(
              key: const Key('workout-settings-sound'),
              icon: Icons.record_voice_over_outlined,
              title: l10n.rp3SoundOptions,
              onTap: () => showSoundOptionsSheet(context),
            ),
            AzmListRow(
              key: const Key('workout-settings-restart-progress'),
              icon: Icons.settings_backup_restore,
              title: l10n.prg2RestartRow,
              showDivider: false,
              onTap: () => showRestartProgressSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// D-060 Q4: explanatory copy is available without opening or mutating
/// the rest picker. This dialog has no provider or persistence callbacks.
Future<void> _showRestHelp(BuildContext context) {
  final l10n = AppL10n.of(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('workout-settings-rest-help'),
      scrollable: true,
      title: Text(l10n.cw1bExerciseInfo(l10n.rp3bRestTimer)),
      content: Text(l10n.rp3SettingsRestHint),
      actions: <Widget>[
        TextButton(
          key: const Key('workout-settings-rest-help-done'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.rp3bSettingsDone),
        ),
      ],
    ),
  );
}

/// 1.8.0 `p119` ("Gender"): the gender and the birth year, each a row that
/// opens its dialog. Both are kept on this device only until BEP1
/// (RP5-B01/B02); the birth year stops at 18 years ago (D-041) and never
/// replaces the 18+ attestation.
class WorkoutProfileScreen extends ConsumerWidget {
  const WorkoutProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final profile = ref.watch(deviceProfileControllerProvider);
    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        title: Text(l10n.rp5SettingsGender),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('workout-profile'),
          children: <Widget>[
            AzmListRow(
              key: const Key('workout-profile-gender'),
              icon: Icons.wc,
              title: l10n.rp5SettingsGender,
              value: switch (profile.gender) {
                AzmGender.male => l10n.rp5GenderMale,
                AzmGender.female => l10n.rp5GenderFemale,
                null => l10n.rp5SettingsNotSet,
              },
              onTap: () => _editGender(context, ref, profile.gender),
            ),
            // MEDIA1 (D-061 Q-5, RFC-0011 §C.5): who demonstrates the
            // exercises; follows the gender until chosen, device-only.
            AzmListRow(
              key: const Key('workout-profile-media-model'),
              icon: Icons.accessibility_new,
              title: l10n.media1ModelRow,
              subtitle: l10n.media1ModelHint,
              value: switch (ref.watch(mediaModelProvider)) {
                MediaModelChoice.male => l10n.rp5GenderMale,
                MediaModelChoice.female => l10n.rp5GenderFemale,
              },
              onTap: () => _editMediaModel(context, ref),
            ),
            AzmListRow(
              key: const Key('workout-profile-birth-year'),
              icon: Icons.cake_outlined,
              title: l10n.rp5SettingsBirthYear,
              value: profile.birthYear?.toString() ?? l10n.rp5SettingsNotSet,
              onTap: () => _editBirthYear(context, ref, profile.birthYear),
            ),
            Padding(
              padding: const EdgeInsets.all(AzmTokens.spaceMd),
              child: Text(
                l10n.rp5BodyDeviceNote,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: surfaces.mutedText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The gender dialog (d080's shape: centred title, choices, CANCEL / SET).
Future<void> _editGender(
  BuildContext context,
  WidgetRef ref,
  AzmGender? current,
) async {
  final l10n = AppL10n.of(context);
  final chosen = await showDialog<AzmGender>(
    context: context,
    builder: (context) {
      var selected = current;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(l10n.rp5SettingsGender, textAlign: TextAlign.center),
          content: RadioGroup<AzmGender>(
            groupValue: selected,
            onChanged: (value) => setState(() => selected = value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final gender in AzmGender.values)
                  RadioListTile<AzmGender>(
                    key: Key('settings-gender-${gender.name}'),
                    value: gender,
                    title: Text(
                      gender == AzmGender.male
                          ? l10n.rp5GenderMale
                          : l10n.rp5GenderFemale,
                    ),
                  ),
              ],
            ),
          ),
          actions: <Widget>[
            _DialogAction(
              label: l10n.rp5DialogCancel,
              onPressed: () => Navigator.of(context).pop(),
              muted: true,
            ),
            _DialogAction(
              key: const Key('settings-dialog-set'),
              label: l10n.rp5DialogSet,
              onPressed: selected == null
                  ? null
                  : () => Navigator.of(context).pop(selected),
            ),
          ],
        ),
      );
    },
  );
  if (chosen == null) return;
  await ref
      .read(deviceProfileControllerProvider.notifier)
      .update((profile) => profile.copyWith(gender: chosen));
}

/// MEDIA1: the exercise-model dialog, the gender dialog's shape.
Future<void> _editMediaModel(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final chosen = await showDialog<MediaModelChoice>(
    context: context,
    builder: (context) {
      var selected = ref.read(mediaModelProvider);
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(l10n.media1ModelRow, textAlign: TextAlign.center),
          content: RadioGroup<MediaModelChoice>(
            groupValue: selected,
            onChanged: (value) {
              if (value != null) setState(() => selected = value);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final choice in MediaModelChoice.values)
                  RadioListTile<MediaModelChoice>(
                    key: Key('settings-media-model-${choice.name}'),
                    value: choice,
                    title: Text(
                      choice == MediaModelChoice.male
                          ? l10n.rp5GenderMale
                          : l10n.rp5GenderFemale,
                    ),
                  ),
              ],
            ),
          ),
          actions: <Widget>[
            _DialogAction(
              label: l10n.rp5DialogCancel,
              onPressed: () => Navigator.of(context).pop(),
              muted: true,
            ),
            _DialogAction(
              key: const Key('settings-dialog-set'),
              label: l10n.rp5DialogSet,
              onPressed: () => Navigator.of(context).pop(selected),
            ),
          ],
        ),
      );
    },
  );
  if (chosen == null) return;
  await ref.read(mediaModelChoiceControllerProvider.notifier).select(chosen);
}

/// The birth-year dialog: d080's stepper (‹ 1990 ›) between CANCEL and
/// SET, one adjustable value to a screen reader.
Future<void> _editBirthYear(
  BuildContext context,
  WidgetRef ref,
  int? current,
) async {
  final l10n = AppL10n.of(context);
  final (first, last) = DeviceProfile.birthYearRange(DateTime.now());
  final chosen = await showDialog<int>(
    context: context,
    builder: (context) {
      var year = (current ?? last - 12).clamp(first, last);
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(l10n.rp5SettingsBirthYear, textAlign: TextAlign.center),
          content: Semantics(
            slider: true,
            label: l10n.rp5SettingsBirthYear,
            value: '$year',
            increasedValue: '${(year + 1).clamp(first, last)}',
            decreasedValue: '${(year - 1).clamp(first, last)}',
            onIncrease: year < last ? () => setState(() => year++) : null,
            onDecrease: year > first ? () => setState(() => year--) : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                IconButton(
                  key: const Key('settings-birth-year-earlier'),
                  tooltip: l10n.rp5BirthYearEarlier,
                  onPressed: year > first ? () => setState(() => year--) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '$year',
                      key: const Key('settings-birth-year-value'),
                      style: Theme.of(context).textTheme.displayMedium,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('settings-birth-year-later'),
                  tooltip: l10n.rp5BirthYearLater,
                  onPressed: year < last ? () => setState(() => year++) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            _DialogAction(
              label: l10n.rp5DialogCancel,
              onPressed: () => Navigator.of(context).pop(),
              muted: true,
            ),
            _DialogAction(
              key: const Key('settings-dialog-set'),
              label: l10n.rp5DialogSet,
              onPressed: () => Navigator.of(context).pop(year),
            ),
          ],
        ),
      );
    },
  );
  if (chosen == null) return;
  await ref
      .read(deviceProfileControllerProvider.notifier)
      .update((profile) => profile.copyWith(birthYear: chosen));
}

class _DialogAction extends StatelessWidget {
  const _DialogAction({
    required this.label,
    required this.onPressed,
    super.key,
    this.muted = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: muted
            ? context.azmSurfaces.mutedText
            : context.azmSurfaces.accent,
        textStyle: Theme.of(context).textTheme.bodyLarge,
      ),
      child: Text(label),
    );
  }
}
