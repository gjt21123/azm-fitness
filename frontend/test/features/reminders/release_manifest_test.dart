import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// SR6/RFC-0002 acceptance criterion 6 (TM-29): the manifest declares the
/// two reminder permissions, no exact-alarm permission, no exported
/// receiver and no Firebase or analytics component. SR6b adds the snooze
/// action's receiver (also unexported) and the small-icon reference.
/// SEC1 (S19-F06) adds the backup policy: no Auto Backup and no device
/// transfer, with every data domain excluded on both paths.
///
/// The source manifest is always checked. The **merged release** manifest is
/// checked when `AZM_RELEASE_MANIFEST` names a file holding the output of
/// `apkanalyzer manifest print build/app/outputs/flutter-apk/app-release.apk`
/// (the handoff records that run); otherwise that test is skipped.
void main() {
  void expectReminderRules(String raw, {required bool merged}) {
    // Comments may name what is forbidden; only declarations count.
    final manifest = raw.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(manifest, isNot(contains('SCHEDULE_EXACT_ALARM')));
    expect(manifest, isNot(contains('USE_EXACT_ALARM')));
    expect(manifest, isNot(contains('USE_FULL_SCREEN_INTENT')));
    expect(manifest.toLowerCase(), isNot(contains('firebase')));
    expect(manifest.toLowerCase(), isNot(contains('analytics')));

    final components = RegExp(r'<(activity|receiver|service|provider)\b[^>]*>')
        .allMatches(manifest)
        .map((m) => m.group(0)!)
        .toList();
    final reminderReceivers = components
        .where((c) => c.contains('flutterlocalnotifications'))
        .toList();
    // SR6: the scheduled and boot receivers; SR6b: the snooze action's.
    expect(reminderReceivers, hasLength(3));
    expect(
      reminderReceivers.where((c) => c.contains('.ActionBroadcastReceiver')),
      hasLength(1),
    );
    for (final receiver in reminderReceivers) {
      expect(receiver, contains('android:exported="false"'), reason: receiver);
    }
    // SR6-D06: anything else exported is either the launcher activity or
    // guarded by a permission (the merged release manifest carries
    // androidx's ProfileInstallReceiver behind `android.permission.DUMP` and
    // google_sign_in's RevocationBoundService behind a GMS permission).
    for (final component in components) {
      if (!component.contains('android:exported="true"')) continue;
      if (component.contains('.MainActivity')) continue;
      // HC1 (RFC-0006 §C.2, TM-38): Health Connect on Android 13 and lower
      // must be able to start the privacy-policy rationale, so it cannot
      // carry a permission; it opens one fixed URL and nothing else
      // (test/features/health_connect/hc1_release_manifest_test.dart).
      if (component.contains('.HealthPermissionsRationaleActivity"')) continue;
      // HC1-D05: connect-client 1.1.0 merges its SDK service, exported for the
      // Health Connect app to bind; the library checks in code that the
      // caller's uid is com.google.android.apps.healthdata and throws
      // SecurityException otherwise. Removing it breaks Android 13 and lower.
      if (component.contains(
        'androidx.health.platform.client.impl.sdkservice.HealthDataSdkService',
      )) {
        continue;
      }
      expect(
        component,
        contains('android:permission="'),
        reason: 'an exported component must be permission-guarded: $component',
      );
    }
    // SR6b: the monochrome small icon is referenced, so shrinking keeps it.
    expect(manifest, contains('com.azm.fit.reminder_small_icon'));

    // SEC1/S19-F06: backup off. apkanalyzer prints resource references as
    // ids in the merged manifest, so only the source names them.
    final application = RegExp(r'<application\b[^>]*>')
        .firstMatch(manifest)!
        .group(0)!;
    expect(application, contains('android:allowBackup="false"'));
    expect(application, contains('android:fullBackupContent='));
    expect(application, contains('android:dataExtractionRules='));
    if (!merged) {
      expect(
        application,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
      expect(
        application,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
    }
    if (merged) {
      expect(
        components.where(
          (c) =>
              c.startsWith('<receiver') &&
              c.contains('android:exported="true"') &&
              !c.contains('android:permission="'),
        ),
        isEmpty,
      );
    }
  }

  test('source AndroidManifest.xml', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expectReminderRules(manifest, merged: false);
  });

  group('SEC1/S19-F06 backup rules exclude every domain', () {
    const domains = <String>[
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    ];

    String rules(String name) =>
        File('android/app/src/main/res/xml/$name.xml')
            .readAsStringSync()
            .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

    void expectAllExcluded(String section, {required String where}) {
      expect(section, isNot(contains('<include')), reason: where);
      for (final domain in domains) {
        expect(
          section,
          contains('<exclude domain="$domain" path="."/>'),
          reason: '$where: $domain',
        );
      }
    }

    String sectionOf(String xml, String tag) =>
        RegExp('<$tag>(.*?)</$tag>', dotAll: true).firstMatch(xml)!.group(1)!;

    test('data_extraction_rules.xml (Android 12+): cloud backup and '
        'device transfer', () {
      final xml = rules('data_extraction_rules');
      expectAllExcluded(sectionOf(xml, 'cloud-backup'), where: 'cloud-backup');
      expectAllExcluded(
        sectionOf(xml, 'device-transfer'),
        where: 'device-transfer',
      );
    });

    test('backup_rules.xml (Android 11 and older)', () {
      final xml = rules('backup_rules');
      expectAllExcluded(
        sectionOf(xml, 'full-backup-content'),
        where: 'full-backup-content',
      );
    });
  });

  final mergedPath = Platform.environment['AZM_RELEASE_MANIFEST'];
  test(
    'merged release manifest (apkanalyzer)',
    () {
      expectReminderRules(File(mergedPath!).readAsStringSync(), merged: true);
    },
    skip: mergedPath == null
        ? 'set AZM_RELEASE_MANIFEST to apkanalyzer output to run'
        : false,
  );
}
