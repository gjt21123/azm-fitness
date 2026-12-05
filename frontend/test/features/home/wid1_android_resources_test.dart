import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// WID1 (D-055 C46): the Android side of the home-screen widgets, checked
/// from the sources (the widgets themselves run only on a device, DV3).
///
/// - four unexported widget receivers, each with its provider info;
/// - `supportsRtl` for the Arabic mirror, and no new permission;
/// - every widget string in English and Arabic, the shared titles and
///   weekday names worded as the ARB files word them;
/// - the 13 sp text floor in every widget layout.
void main() {
  const res = 'android/app/src/main/res';
  String read(String path) => File(path).readAsStringSync();
  String stripComments(String raw) =>
      raw.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

  Map<String, String> strings(String path) => <String, String>{
    for (final match in RegExp(
      r'<string name="([a-z0-9_]+)">(.*?)</string>',
    ).allMatches(stripComments(read(path))))
      match.group(1)!: match.group(2)!.replaceAll(r"\'", "'"),
  };

  List<String> array(String path, String name) {
    final body = RegExp(
      '<string-array name="$name">(.*?)</string-array>',
      dotAll: true,
    ).firstMatch(read(path))!.group(1)!;
    return RegExp(r'<item>(.*?)</item>')
        .allMatches(body)
        .map((m) => m.group(1)!)
        .toList();
  }

  Map<String, Object?> arb(String locale) =>
      jsonDecode(read('lib/app/l10n/app_$locale.arb')) as Map<String, Object?>;

  test('four unexported widget receivers with their provider info', () {
    final manifest = stripComments(
      read('android/app/src/main/AndroidManifest.xml'),
    );
    final receivers = RegExp(r'<receiver\b[^>]*>.*?</receiver>', dotAll: true)
        .allMatches(manifest)
        .map((m) => m.group(0)!)
        .where((r) => r.contains('android.appwidget.provider'))
        .toList();
    final names = <String, String>{
      '.StreakWidgetSmall': 'wid1_streak_small_info',
      '.StreakWidget': 'wid1_streak_wide_info',
      '.WeeklyGoalWidgetSmall': 'wid1_goal_small_info',
      '.WeeklyGoalWidget': 'wid1_goal_wide_info',
    };
    expect(receivers, hasLength(names.length));
    for (final entry in names.entries) {
      final receiver = receivers.singleWhere(
        (r) => r.contains('android:name="${entry.key}"'),
      );
      expect(receiver, contains('android:exported="false"'));
      expect(receiver, contains('android.appwidget.action.APPWIDGET_UPDATE'));
      expect(receiver, contains('@xml/${entry.value}'));
      final info = read('$res/xml/${entry.value}.xml');
      expect(info, contains('android:updatePeriodMillis="0"'));
      expect(info, contains('android:widgetCategory="home_screen"'));
      final layout = RegExp(r'android:initialLayout="@layout/(\w+)"')
          .firstMatch(info)!
          .group(1)!;
      expect(File('$res/layout/$layout.xml').existsSync(), isTrue);
    }
    expect(manifest, contains('android:supportsRtl="true"'));
    // The widgets add no permission: no network of their own, no exact alarm.
    expect(RegExp(r'<uses-permission ').allMatches(manifest), hasLength(9));
  });

  test('every widget string in English and Arabic, the shared wording as '
      'in the ARB files', () {
    final en = strings('$res/values/wid1_strings.xml');
    final ar = strings('$res/values-ar/wid1_strings.xml');
    expect(en.keys.toSet(), ar.keys.toSet());
    expect(en, isNotEmpty);
    for (final value in <String>[...en.values, ...ar.values]) {
      expect(value.trim(), isNotEmpty);
    }
    expect(en['wid1_streak_title'], arb('en')['rp2bStreakTitle']);
    expect(ar['wid1_streak_title'], arb('ar')['rp2bStreakTitle']);
    expect(en['wid1_goal_title'], arb('en')['homeWeeklyGoalTitle']);
    expect(ar['wid1_goal_title'], arb('ar')['homeWeeklyGoalTitle']);

    // Monday first, as java.time.DayOfWeek; the ARB's PF4 short names.
    const keys = <String>['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'other'];
    for (final locale in <String>['en', 'ar']) {
      final select = arb(locale)['pf4WeekdayShort']! as String;
      final expected = <String>[
        for (final key in keys)
          RegExp('$key\\{([^}]*)\\}').firstMatch(select)!.group(1)!,
      ];
      final dir = locale == 'en' ? 'values' : 'values-ar';
      expect(
        array('$res/$dir/wid1_strings.xml', 'wid1_weekday_short'),
        expected,
      );
    }

    // Arabic plurals carry all six forms.
    final arPlurals = read('$res/values-ar/wid1_strings.xml');
    for (final quantity in <String>[
      'zero',
      'one',
      'two',
      'few',
      'many',
      'other',
    ]) {
      expect(arPlurals, contains('quantity="$quantity"'));
    }
  });

  test('the 13 sp floor and no hard-coded text in the widget layouts', () {
    final layouts = Directory('$res/layout')
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('wid1_'))
        .toList();
    expect(layouts, hasLength(6));
    for (final file in layouts) {
      final xml = stripComments(file.readAsStringSync());
      for (final size in RegExp(
        r'android:textSize="(\d+)sp"',
      ).allMatches(xml)) {
        expect(
          int.parse(size.group(1)!),
          greaterThanOrEqualTo(13),
          reason: file.path,
        );
      }
      expect(xml, isNot(contains('android:text="')), reason: file.path);
    }
  });
}
