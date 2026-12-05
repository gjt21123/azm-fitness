import '../../../app/l10n/app_localizations.dart';
import '../../profile/application/device_profile.dart';
import '../../workout/data/exercise_reaction_store.dart';
import '../../workout/data/workout_edits_store.dart';

/// RFC-0005 §D.2 and RFC-0007 §E (BEP1c): the "On this device only" lines of
/// the export summary. They list what AZM keeps on the phone and never sends:
/// reminders, workout settings, likes and dislikes, preview order and edits,
/// gender, birth year, focus areas, activity level, and — for a guest, or
/// before the one-time copy to the account — weight and height. Canonical
/// units (kg, cm). The lines are in the summary only, never in the JSON.
List<String> deviceSummaryLines({
  required AppL10n l10n,
  required int reminders,
  required Map<String, ExerciseReaction> reactions,
  required WorkoutEdits edits,
  required DeviceProfile profile,
  double? deviceWeightKg,
  double? deviceHeightCm,
}) {
  String orNotSet(String? value) => value ?? l10n.bep1cDeviceNotSet;
  final likes = reactions.values
      .where((reaction) => reaction == ExerciseReaction.like)
      .length;
  final dislikes = reactions.length - likes;
  final focus = <String>[
    for (final area in AzmFocusArea.values)
      if (profile.focusAreas.contains(area))
        switch (area) {
          AzmFocusArea.fullBody => l10n.rp5FocusFullBody,
          AzmFocusArea.arm => l10n.rp5FocusArm,
          AzmFocusArea.chest => l10n.rp5FocusChest,
          AzmFocusArea.abs => l10n.rp5FocusAbs,
          AzmFocusArea.leg => l10n.rp5FocusLeg,
        },
  ];
  final weightKg = deviceWeightKg ?? profile.weightKg;
  final heightCm = deviceHeightCm ?? profile.heightCm;
  return <String>[
    l10n.privacySummaryDeviceReminders(reminders),
    l10n.bep1cDeviceWorkoutSettings,
    l10n.bep1cDeviceLikes(likes),
    l10n.bep1cDeviceDislikes(dislikes),
    l10n.bep1cDeviceEdits(edits.values.where((e) => e.isNotEmpty).length),
    l10n.bep1cDeviceGender(
      orNotSet(switch (profile.gender) {
        AzmGender.male => l10n.rp5GenderMale,
        AzmGender.female => l10n.rp5GenderFemale,
        null => null,
      }),
    ),
    l10n.bep1cDeviceBirthYear(orNotSet(profile.birthYear?.toString())),
    l10n.bep1cDeviceFocusAreas(
      orNotSet(
        focus.isEmpty
            ? null
            : focus.join(l10n.localeName == 'ar' ? '، ' : ', '),
      ),
    ),
    l10n.bep1cDeviceActivity(
      orNotSet(switch (profile.activityLevel) {
        AzmActivityLevel.sedentary => l10n.rp5ActivitySedentary,
        AzmActivityLevel.lightlyActive => l10n.rp5ActivityLightly,
        AzmActivityLevel.moderatelyActive => l10n.rp5ActivityModerately,
        AzmActivityLevel.veryActive => l10n.rp5ActivityVery,
        null => null,
      }),
    ),
    if (weightKg != null) l10n.bep1cDeviceWeight(_number(weightKg)),
    if (heightCm != null) l10n.bep1cDeviceHeight(_number(heightCm)),
  ];
}

/// Up to one decimal, without a trailing ".0".
String _number(double value) {
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(1);
}
