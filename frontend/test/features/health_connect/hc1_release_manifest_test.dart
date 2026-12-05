import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// HC1 criterion 11 (RFC-0006 §C.2, §J, Q-8), amended by HC2 (RFC-0006 A1
/// §C.1): the manifest declares exactly the six Health Connect permissions,
/// the Health Connect package query and the privacy-policy rationale entries
/// (TM-38); Gradle raises `minSdk` to 26 and pins the Jetpack client.
///
/// The source manifest is always checked. The **merged release** manifest is
/// checked when `AZM_RELEASE_MANIFEST` names a file holding the output of
/// `apkanalyzer manifest print …/app-arm64-v8a-release.apk` (the handoff
/// records that run): the library may merge entries of its own.
void main() {
  // apkanalyzer prints one attribute per line: compare with whitespace
  // collapsed.
  String withoutComments(String raw) => raw
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(' />', '/>')
      .replaceAll(' >', '>');

  void expectHealthConnectRules(String raw, {required bool merged}) {
    final manifest = withoutComments(raw);
    final health = RegExp(r'android\.permission\.health\.[A-Z_]+')
        .allMatches(
          // Only declarations count: the alias's guard is a system
          // permission, not a health one.
          RegExp(r'<uses-permission[^>]*>')
              .allMatches(manifest)
              .map((m) => m.group(0)!)
              .join('\n'),
        )
        .map((m) => m.group(0)!)
        .toSet();
    // HC2 (RFC-0006 A1 §C.1, criterion 11): exactly six, adding weight and
    // height read and write.
    expect(health, <String>{
      'android.permission.health.WRITE_EXERCISE',
      'android.permission.health.WRITE_ACTIVE_CALORIES_BURNED',
      'android.permission.health.READ_WEIGHT',
      'android.permission.health.WRITE_WEIGHT',
      'android.permission.health.READ_HEIGHT',
      'android.permission.health.WRITE_HEIGHT',
    });
    expect(manifest, isNot(contains('READ_HEALTH_DATA')));
    expect(manifest, isNot(contains('READ_HEALTH_DATA_IN_BACKGROUND')));
    expect(manifest, isNot(contains('READ_HEALTH_DATA_HISTORY')));
    expect(
      RegExp(r'android\.permission\.health\.READ_[A-Z_]+')
          .allMatches(manifest)
          .map((m) => m.group(0))
          .toSet(),
      <String>{
        'android.permission.health.READ_WEIGHT',
        'android.permission.health.READ_HEIGHT',
      },
    );

    expect(
      manifest,
      contains('<package android:name="com.google.android.apps.healthdata"'),
    );

    final activity = RegExp(
      r'<activity\b[^>]*HealthPermissionsRationaleActivity"[^>]*>(.*?)</activity>',
      dotAll: true,
    ).firstMatch(manifest);
    expect(activity, isNotNull, reason: 'the rationale activity');
    expect(activity!.group(0), contains('android:exported="true"'));
    expect(
      activity.group(1),
      contains('androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE'),
    );
    // TM-38: no deep link, no data scheme, nothing browsable.
    expect(activity.group(1), isNot(contains('<data')));
    expect(activity.group(1), isNot(contains('BROWSABLE')));

    final alias =
        RegExp(r'<activity-alias\b([^>]*)>(.*?)</activity-alias>', dotAll: true)
            .allMatches(manifest)
            .where((m) => m.group(2)!.contains('VIEW_PERMISSION_USAGE'));
    expect(alias, hasLength(1));
    final attributes = alias.single.group(1)!;
    expect(attributes, contains('android:exported="true"'));
    expect(
      attributes,
      contains(
        'android:permission="android.permission.START_VIEW_PERMISSION_USAGE"',
      ),
    );
    expect(attributes, contains('HealthPermissionsRationaleActivity'));
    expect(
      alias.single.group(2),
      contains('android.intent.category.HEALTH_PERMISSIONS'),
    );

    if (merged) {
      // apkanalyzer prints the effective minimum SDK.
      expect(manifest, contains('android:minSdkVersion="26"'));
      // HC1-D05: the library's own SDK service, exported for the Health
      // Connect app to bind (its code accepts only that app's uid), with no
      // other action.
      final service = RegExp(
        r'<service\b[^>]*HealthDataSdkService"[^>]*>(.*?)</service>',
      ).firstMatch(manifest);
      expect(service, isNotNull);
      expect(RegExp('<action ').allMatches(service!.group(1)!), hasLength(1));
      expect(
        service.group(1),
        contains('androidx.health.platform.client.ACTION_BIND_SDK_SERVICE'),
      );
    }
  }

  test('source AndroidManifest.xml', () {
    expectHealthConnectRules(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      merged: false,
    );
  });

  test('merged release manifest', () {
    final path = Platform.environment['AZM_RELEASE_MANIFEST'];
    expectHealthConnectRules(File(path!).readAsStringSync(), merged: true);
  }, skip: Platform.environment['AZM_RELEASE_MANIFEST'] == null);

  test('Gradle: minSdk 26 and the pinned Jetpack client (Q-1, Q-8)', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('minSdk = 26'));
    expect(gradle, isNot(contains('minSdk = flutter.minSdkVersion')));
    expect(
      gradle,
      contains(
        'implementation("androidx.health.connect:connect-client:1.1.0")',
      ),
    );
    // The testing library never ships.
    expect(
      gradle,
      isNot(
        contains('implementation("androidx.health.connect:connect-testing'),
      ),
    );
    expect(gradle, contains('resValue("string", "azm_privacy_policy_url"'));
  });
}
