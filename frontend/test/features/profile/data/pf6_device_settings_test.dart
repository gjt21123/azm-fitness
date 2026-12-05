import 'package:azm_app/features/profile/data/device_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF6: `PlatformDeviceSettings` over AZM's `com.azm.fit/device_settings`
/// channel (`DeviceSettingsChannel.kt`): the arguments it sends, the
/// engine list it reads, and `false` instead of a throw when nothing opens.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.azm.fit/device_settings');
  late List<MethodCall> calls;

  void answer(Object? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return handler(call);
        });
  }

  setUp(() {
    calls = <MethodCall>[];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('the mail carries only the address and the subject', () async {
    answer((_) => true);
    final opened = await PlatformDeviceSettings().sendEmail(
      address: 'support@azm.app',
      subject: 'AZM feedback (version 0.1)',
    );
    expect(opened, isTrue);
    expect(calls.single.method, 'sendEmail');
    expect(calls.single.arguments, <String, Object?>{
      'address': 'support@azm.app',
      'subject': 'AZM feedback (version 0.1)',
    });
  });

  test('the intents name their method and engine', () async {
    answer((_) => true);
    final settings = PlatformDeviceSettings();
    expect(await settings.openTtsSettings(), isTrue);
    expect(await settings.installTtsData(engine: 'e'), isTrue);
    expect(await settings.findTtsEngines(), isTrue);
    expect(await settings.openStoreListing(), isTrue);
    expect(calls.map((call) => call.method), <String>[
      'openTtsSettings',
      'installTtsData',
      'findTtsEngines',
      'openStoreListing',
    ]);
    expect(calls[1].arguments, <String, Object?>{'engine': 'e'});
  });

  test('the engine list keeps well-formed entries and labels', () async {
    answer(
      (call) => switch (call.method) {
        'ttsEngines' => <Object?>[
          <String, String>{'name': 'g', 'label': 'Google'},
          <String, String>{'name': 'x', 'label': ''},
          <String, Object?>{'name': 3},
        ],
        'defaultTtsEngine' => 'g',
        _ => null,
      },
    );
    final settings = PlatformDeviceSettings();
    final engines = await settings.ttsEngines();
    expect(engines.map((e) => '${e.name}:${e.label}'), <String>[
      'g:Google',
      'x:x',
    ]);
    expect(await settings.defaultTtsEngine(), 'g');
  });

  test('a missing activity or channel answers false or empty', () async {
    answer((call) => call.method == 'ttsEngines' ? null : false);
    final settings = PlatformDeviceSettings();
    expect(await settings.openTtsSettings(), isFalse);
    expect(await settings.ttsEngines(), isEmpty);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(await settings.openStoreListing(), isFalse);
    expect(await settings.ttsEngines(), isEmpty);
    expect(await settings.defaultTtsEngine(), isNull);
  });

  test('other platforms never call the Android channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    answer((_) => true);
    final settings = PlatformDeviceSettings();
    expect(
      await settings.sendEmail(address: 'support@azm.app', subject: 's'),
      isFalse,
    );
    expect(await settings.ttsEngines(), isEmpty);
    expect(calls, isEmpty);
  });
}
