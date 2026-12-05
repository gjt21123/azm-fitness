import 'dart:io';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/core/mocks/contract_fixtures.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:azm_app/features/privacy/data/data_export_summary.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// SB3b (RFC-0005 §D.3–D.4): the readable summary renders RTL and LTR from
/// the `data-export.v1.md` fixture with no script and every value escaped,
/// and the files land in the cache directory only and are removed again.
void main() {
  late AppL10n arabic;
  late AppL10n english;

  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
    arabic = await AppL10n.delegate.load(const Locale('ar'));
    english = await AppL10n.delegate.load(const Locale('en'));
  });

  Map<String, Object?> fixture() =>
      ContractFixtures.decode(ContractFixtures.dataExportJson);

  test('Arabic renders right to left with the localized sections', () {
    final html = renderDataExportSummary(
      export: fixture(),
      l10n: arabic,
      languageCode: 'ar',
      deviceLines: <String>[arabic.privacySummaryDeviceReminders(2)],
    );
    expect(html, contains('<html lang="ar" dir="rtl">'));
    expect(html, contains(arabic.privacySummaryWorkouts));
    expect(html, contains('الجسم كاملًا أ'));
    expect(html, contains(arabic.privacySummaryStatusCompleted));
    expect(html, contains(arabic.privacySummaryDevice));
    expect(html, contains('تذكيران للتمرين'));
    // 1 100 active seconds are 18 whole minutes.
    expect(html, contains('<td>18</td>'));
  });

  test('English renders left to right; the renewed notice is accepted', () {
    final html = renderDataExportSummary(
      export: fixture(),
      l10n: english,
      languageCode: 'en',
    );
    expect(html, contains('<html lang="en" dir="ltr">'));
    expect(html, contains('user@example.test'));
    expect(html, contains('Accepted Oct 24, 2026'));
    expect(html, isNot(contains('Withdrawn')));
  });

  test('there is no script, a strict CSP, and values are escaped', () {
    final export = fixture();
    final sessions = (export['workout_sessions']! as List<Object?>)
        .cast<Map<String, Object?>>();
    sessions.first['workout_title'] = '<script>alert(1)</script>';
    final html = renderDataExportSummary(
      export: export,
      l10n: english,
      languageCode: 'en',
    );
    expect(html.toLowerCase(), isNot(contains('<script')));
    expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
    expect(
      html,
      contains("content=\"default-src 'none'; style-src 'unsafe-inline'\""),
    );
  });

  test('an empty export still renders every section', () {
    final html = renderDataExportSummary(
      export: <String, Object?>{
        'format': 'azm-data-export',
        'format_version': 1,
        'profile': null,
        'workout_sessions': <Object?>[],
        'future_section': <Object?>[1, 2, 3],
      },
      l10n: english,
      languageCode: 'en',
    );
    expect(html, contains(english.privacySummaryWorkouts));
    expect(html, contains(english.privacySummaryNone));
    expect(html, contains(english.privacySummaryGuestAccount));
  });

  group('files', () {
    late Directory cache;
    late DataExportFiles files;

    setUp(() async {
      cache = await Directory.systemTemp.createTemp('sb3b_cache');
      files = DataExportFiles(cacheDirectory: () async => cache);
    });

    tearDown(() async {
      if (await cache.exists()) await cache.delete(recursive: true);
    });

    test('both files are written under the cache directory only', () async {
      final paths = await files.write(
        export: fixture(),
        summaryHtml: '<!DOCTYPE html>',
        localDate: DateTime(2026, 10, 24),
      );
      expect(paths, hasLength(2));
      expect(paths.first, endsWith('/azm-data-2026-10-24.json'));
      expect(paths.last, endsWith('/azm-data-2026-10-24.html'));
      for (final path in paths) {
        expect(path, startsWith(cache.path));
        expect(File(path).existsSync(), isTrue);
      }
      expect(
        File(paths.first).readAsStringSync(),
        contains('"format": "azm-data-export"'),
      );
    });

    test('deleteAll removes the files and the share copies', () async {
      final paths = await files.write(
        export: fixture(),
        summaryHtml: '<!DOCTYPE html>',
        localDate: DateTime(2026, 10, 24),
      );
      final shareCopy = File(
        '${cache.path}/share_plus/x/azm-data-2026-10-24.json',
      )..createSync(recursive: true);
      final other = File('${cache.path}/share_plus/other.txt')
        ..createSync(recursive: true);

      await files.deleteAll();

      for (final path in paths) {
        expect(File(path).existsSync(), isFalse);
      }
      expect(shareCopy.existsSync(), isFalse);
      expect(other.existsSync(), isTrue, reason: 'not an AZM export');
    });

    test('writing again replaces the earlier export', () async {
      await files.write(
        export: fixture(),
        summaryHtml: 'a',
        localDate: DateTime(2026, 10, 23),
      );
      await files.write(
        export: fixture(),
        summaryHtml: 'b',
        localDate: DateTime(2026, 10, 24),
      );
      final names = Directory('${cache.path}/${DataExportFiles.folderName}')
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toSet();
      expect(names, <String>{
        'azm-data-2026-10-24.json',
        'azm-data-2026-10-24.html',
      });
    });
  });
}
