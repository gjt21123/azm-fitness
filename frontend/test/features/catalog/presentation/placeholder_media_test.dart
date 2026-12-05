import 'dart:convert';
import 'dart:io';

import 'package:azm_app/features/catalog/domain/placeholder_media.dart';
import 'package:flutter_test/flutter_test.dart';

/// The bundled `bundled_placeholder` assets must stay in step with the frozen
/// launch catalog.
///
/// S11 froze 30 `placeholder_key` values and the app shipped assets for two of
/// them, so 28 exercises rendered a generic icon against the real development
/// catalog. This test is the drift guard: it reads the same frozen content
/// file the import and the generator read, so adding an exercise without
/// running `dart run tool/generate_placeholder_media.dart` fails here rather
/// than shipping a silent gap.
void main() {
  const contentPath = '../backend/content/exercise-catalog.v1.json';

  List<String> frozenKeys() {
    final content = jsonDecode(
      File(contentPath).readAsStringSync(),
    ) as Map<String, dynamic>;
    final rule =
        (content['media'] as Map<String, dynamic>)['placeholder_key_rule'];
    expect(
      rule,
      "placeholder_<slug with '-' replaced by '_'>",
      reason: 'the naming rule this test derives keys with is frozen by S11',
    );
    return (content['exercises'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((e) => 'placeholder_${(e['slug'] as String).replaceAll('-', '_')}')
        .toList(growable: false)
      ..sort();
  }

  test('the registry covers every frozen placeholder key exactly', () {
    expect(kBundledPlaceholderAssets.keys.toList()..sort(), frozenKeys());
    expect(kBundledPlaceholderAssets, hasLength(30));
  });

  test('every registered asset exists and is declared to Flutter', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/exercise_media/'));
    expect(pubspec, contains('- assets/placeholders/'));

    for (final entry in <MapEntry<String, String>>[
      ...kBundledPlaceholderAssets.entries,
      ...kGenericPlaceholderAssets.entries,
      const MapEntry<String, String>('neutral', kNeutralPlaceholderAsset),
    ]) {
      final file = File(entry.value);
      expect(file.existsSync(), isTrue, reason: '${entry.value} is missing');
      final svg = file.readAsStringSync();
      expect(svg, startsWith('<svg'));
      expect(
        svg,
        contains('currentColor'),
        reason: 'the marks are monochrome so the theme tints them',
      );
    }
  });

  test('the asset directory holds nothing the registry does not name', () {
    final onDisk =
        Directory('assets/exercise_media')
            .listSync()
            .whereType<File>()
            .map((f) => f.path.replaceAll(r'\', '/'))
            .toList(growable: false)
          ..sort();
    final registered = kBundledPlaceholderAssets.values.toList()..sort();
    expect(onDisk, registered);
  });

  test('the generic directory holds the 24 figures and the neutral one '
      '(CL1a, RFC-0009 §F)', () {
    final onDisk =
        Directory('assets/placeholders')
            .listSync()
            .whereType<File>()
            .map((f) => f.path.replaceAll(r'\', '/'))
            .toList(growable: false)
          ..sort();
    final registered = <String>[
      ...kGenericPlaceholderAssets.values,
      kNeutralPlaceholderAsset,
    ]..sort();
    expect(onDisk, registered);
    expect(kGenericPlaceholderAssets, hasLength(24));
  });

  test('an unknown key resolves to the neutral figure, never a guessed '
      'path (RFC-0009 §F)', () {
    expect(bundledPlaceholderAsset(null), isNull);
    expect(
      bundledPlaceholderAsset('placeholder_not_shipped'),
      kNeutralPlaceholderAsset,
    );
    expect(
      bundledPlaceholderAsset('placeholder_plank'),
      'assets/exercise_media/placeholder_plank.svg',
    );
  });
}
