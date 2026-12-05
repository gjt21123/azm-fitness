import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../application/device_profile.dart';

/// The device-only profile editors (RP5, F23). RP5b took their rows off the
/// main Settings list (1.8.0 p117); RP3b shows them in Workout Settings
/// (p118, p119), so they live here, outside the Settings screen.

/// F23: the gender dialog, in the d080 dialog's shape (centred title,
/// choices, "CANCEL" / "SET").
///
/// Public for RP3b, which moves the row into Workout Settings (p118).
Future<void> editDeviceGender(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final current = ref.read(deviceProfileControllerProvider).gender;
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
                const SizedBox(height: AzmTokens.spaceSm),
                Text(
                  l10n.rp5BodyDeviceNote,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: context.azmSurfaces.mutedText),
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

/// F23: the birth-year dialog, the d080 stepper (‹ 1990 ›) between
/// "CANCEL" and "SET". The years stop at 18 years ago (D-041).
///
/// Public for RP3b, as [editDeviceGender].
Future<void> editDeviceBirthYear(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final current = ref.read(deviceProfileControllerProvider).birthYear;
  final (first, last) = DeviceProfile.birthYearRange(DateTime.now());
  final chosen = await showDialog<int>(
    context: context,
    builder: (context) {
      var year = (current ?? last - 12).clamp(first, last);
      return StatefulBuilder(
        builder: (context, setState) {
          final text = Theme.of(context).textTheme;
          return AlertDialog(
            title: Text(l10n.rp5SettingsBirthYear, textAlign: TextAlign.center),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  slider: true,
                  label: l10n.rp5SettingsBirthYear,
                  value: '$year',
                  increasedValue: '${(year + 1).clamp(first, last)}',
                  decreasedValue: '${(year - 1).clamp(first, last)}',
                  onIncrease: year < last ? () => setState(() => year++) : null,
                  onDecrease: year > first
                      ? () => setState(() => year--)
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton(
                        key: const Key('settings-birth-year-earlier'),
                        tooltip: l10n.rp5BirthYearEarlier,
                        onPressed: year > first
                            ? () => setState(() => year--)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            '$year',
                            key: const Key('settings-birth-year-value'),
                            style: text.displayMedium,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('settings-birth-year-later'),
                        tooltip: l10n.rp5BirthYearLater,
                        onPressed: year < last
                            ? () => setState(() => year++)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                Text(
                  l10n.rp5BodyDeviceNote,
                  style: text.bodySmall?.copyWith(
                    color: context.azmSurfaces.mutedText,
                  ),
                ),
              ],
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
          );
        },
      );
    },
  );
  if (chosen == null) return;
  await ref
      .read(deviceProfileControllerProvider.notifier)
      .update((profile) => profile.copyWith(birthYear: chosen));
}

/// The d080 dialog's text actions: "CANCEL" grey, "SET" blue.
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
