import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// DEF-16 and DEF-10: counted copy is an ICU plural in both locales, and the
/// progress stat labels no longer carry a count of their own.
void main() {
  final ar = lookupAppL10n(const Locale('ar'));
  final en = lookupAppL10n(const Locale('en'));

  test('daysPerWeekValue agrees with its number in Arabic (QA-07)', () {
    expect(ar.daysPerWeekValue(1), 'يوم واحد');
    expect(ar.daysPerWeekValue(2), 'يومان');
    expect(ar.daysPerWeekValue(3), '3 أيام');
    expect(ar.daysPerWeekValue(7), '7 أيام');
    expect(ar.daysPerWeekValue(11), '11 يومًا');
    expect(ar.daysPerWeekValue(100), '100 يوم');
  });

  test('daysPerWeekValue agrees with its number in English', () {
    expect(en.daysPerWeekValue(1), '1 day');
    expect(en.daysPerWeekValue(2), '2 days');
    expect(en.daysPerWeekValue(3), '3 days');
    expect(en.daysPerWeekValue(11), '11 days');
  });

  test('the preview duration agrees with its number in Arabic (QA-08)', () {
    expect(ar.workoutEstimatedMinutes(1), 'حوالي دقيقة واحدة');
    expect(ar.workoutEstimatedMinutes(2), 'حوالي دقيقتين');
    expect(ar.workoutEstimatedMinutes(5), 'حوالي 5 دقائق');
    expect(ar.workoutEstimatedMinutes(15), 'حوالي 15 دقيقة');
    expect(en.workoutEstimatedMinutes(15), 'About 15 min');
  });

  test('no progress stat label repeats its count (QA-26)', () {
    for (final l10n in <AppL10n>[ar, en]) {
      final labels = <String>[
        l10n.progressSessionsCompleted,
        l10n.progressSessionsAbandoned,
        l10n.progressActiveDuration,
        l10n.progressSetsCompleted,
        l10n.progressSetsSkipped,
        l10n.progressTotalReps,
        l10n.progressTotalVolume,
      ];
      for (final label in labels) {
        expect(label, isNot(contains(RegExp(r'[0-9{}]'))), reason: label);
      }
    }
  });

  test('"enroll" no longer reads as a paid subscription (QA-13)', () {
    expect(ar.actionEnroll, 'ابدأ البرنامج');
    expect(en.actionEnroll, 'Start program');
  });
}
