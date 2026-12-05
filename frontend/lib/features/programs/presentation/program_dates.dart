import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../application/program_controller.dart';

/// DEF-18: a calendar date as people read it — weekday, day and month in the
/// active locale ("الجمعة، 16 أكتوبر" / "Friday, October 16") — instead of
/// the raw `YYYY-MM-DD` the schedule and history used to print.
///
/// `intl`'s date symbols for both supported locales are loaded by
/// `GlobalMaterialLocalizations`, which the app (and every widget test that
/// pumps it) already registers, so no extra initialisation is needed.
///
/// Digits stay Latin in Arabic, like every other number the app prints
/// ("الأسبوع 1", "0/3"): `intl` defaults `ar` to Arabic-Indic digits, which
/// put "٢ سبتمبر" next to "اليوم 1" on the same row.
String formatLongDate(BuildContext context, DateTime date) =>
    (DateFormat.MMMMEEEEd(
      Localizations.localeOf(context).toLanguageTag(),
    )..useNativeDigits = false).format(date);

/// [formatLongDate] for a `YYYY-MM-DD` value such as `started_on`; the raw
/// value when it is not a date, which is data rather than a crash.
String formatLongIsoDate(BuildContext context, String isoDate) {
  final parsed = ProgramSchedule.parseDate(isoDate);
  return parsed == null ? isoDate : formatLongDate(context, parsed);
}
