import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/session_controller.dart';
import '../../profile/application/device_profile.dart';

/// PF5 (D-056 PAR1-Q12): the first day of the week the user chose in
/// onboarding or the weekly-goal editor, everywhere a week is drawn: the
/// Report's strip, the History calendar and weekly summary, and the reminder
/// editor's weekdays. The same sources as Home's `homeFirstWeekdayProvider`:
/// a choice kept on this device first (until it is copied up), then
/// `profiles.week_starts_on`. With neither (no profile yet) the week starts
/// on Sunday in both languages, as the reference's Arabic and English
/// strips do (p114, p133). ISO numbering, like `DateTime.weekday`.
final userFirstWeekdayProvider = Provider<int>((ref) {
  return ref.watch(
        deviceProfileControllerProvider.select((p) => p.firstDayOfWeek),
      ) ??
      ref.watch(
        sessionControllerProvider.select((s) => s.profile?.weekStartsOn),
      ) ??
      DateTime.sunday;
});
