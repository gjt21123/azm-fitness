import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/features/privacy/data/data_export_summary.dart';
import 'package:azm_app/features/privacy/data/device_summary.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/workout/data/exercise_reaction_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// BEP1c (RFC-0007 §E, data-export 1.2.0): the readable summary shows the
/// weight series by local day and the profile's first day of the week, and
/// its "On this device only" section lists what the phone keeps and never
/// sends.
void main() {
  late AppL10n arabic;
  late AppL10n english;

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    arabic = await AppL10n.delegate.load(const Locale('ar'));
    english = await AppL10n.delegate.load(const Locale('en'));
  });

  Map<String, Object?> export() {
    final json = ContractFixtures.decode(ContractFixtures.dataExportJson);
    (json['profile']! as Map<String, Object?>)['week_starts_on'] = 6;
    json['body_measurements'] = <Map<String, Object?>>[
      <String, Object?>{
        'id': 'd1000000-0000-4000-8000-000000000002',
        'local_date': '2026-10-24',
        'measured_at': '2026-10-23T23:12:09+00:00',
        'weight_kg': 72.5,
        'height_m': 1.78,
      },
      <String, Object?>{
        'id': 'd1000000-0000-4000-8000-000000000001',
        'local_date': '2026-10-20',
        'measured_at': '2026-10-20T08:00:00+00:00',
        'weight_kg': 73.1,
        'height_m': null,
      },
    ];
    return json;
  }

  test('English: the weight table, oldest day first, and the first day', () {
    final html = renderDataExportSummary(
      export: export(),
      l10n: english,
      languageCode: 'en',
    );
    expect(html, contains('<h2>Weight and height</h2>'));
    expect(
      html.indexOf('<td>2026-10-20</td>'),
      lessThan(html.indexOf('<td>2026-10-24</td>')),
    );
    expect(html, contains('<td>73.1</td>'));
    expect(html, contains('<td>178.0</td>'));
    expect(html, contains('<td>First day of the week</td><td>Saturday</td>'));
  });

  test('Arabic: the device lines list the phone-only answers', () {
    final lines = deviceSummaryLines(
      l10n: arabic,
      reminders: 2,
      reactions: const <String, ExerciseReaction>{
        'a': ExerciseReaction.like,
        'b': ExerciseReaction.like,
        'c': ExerciseReaction.dislike,
      },
      edits: const <String, Map<String, num>>{
        'free:r1': <String, num>{'i1': 12},
        'free:r2': <String, num>{},
      },
      profile: const DeviceProfile(
        gender: AzmGender.female,
        birthYear: 1990,
        focusAreas: <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.abs},
      ),
      deviceWeightKg: 64,
      deviceHeightCm: 165.5,
    );
    expect(lines, contains('تذكيران للتمرين'));
    expect(lines, contains('تمرينان أعجباك'));
    expect(lines, contains('تمرين واحد لم يعجبك'));
    expect(lines, contains('تمرين واحد بترتيب أو أهداف خاصة بك'));
    expect(lines, contains('الجنس: أنثى'));
    expect(lines, contains('سنة الميلاد: 1990'));
    expect(lines, contains('مناطق التركيز: الذراع، البطن'));
    expect(lines, contains('مستوى النشاط: غير محدد'));
    expect(lines, contains('الوزن: 64 كجم'));
    expect(lines, contains('الطول: 165.5 سم'));

    final html = renderDataExportSummary(
      export: export(),
      l10n: arabic,
      languageCode: 'ar',
      deviceLines: lines,
    );
    expect(html, contains('<li>الجنس: أنثى</li>'));
    expect(html, contains('<td>أول يوم في الأسبوع</td><td>السبت</td>'));
  });

  test('an account whose body values are in the export lists none here', () {
    final lines = deviceSummaryLines(
      l10n: english,
      reminders: 0,
      reactions: const <String, ExerciseReaction>{},
      edits: const <String, Map<String, num>>{},
      profile: const DeviceProfile(),
    );
    expect(lines.where((line) => line.startsWith('Weight')), isEmpty);
    expect(lines, contains('Gender: not set'));
    expect(lines, contains('No liked exercises'));
  });
}
