import 'dart:convert' show json;
import 'dart:io' show Directory, File;

import 'package:flutter_test/flutter_test.dart';

import 'content_backed.dart';

/// CB1 (DR12I-F01): the content-backed fixtures merge the programme shards
/// as `backend/scripts/programs.mjs build` does for the seeds: un-staged
/// shards' `rereleases` and `program_rereleases` replace the base entry;
/// a staged shard is left out.
void main() {
  const root = '../backend/content';

  Map<String, dynamic> read(String path) =>
      json.decode(File('$root/$path').readAsStringSync())
          as Map<String, dynamic>;

  Map<String, dynamic> baseOrShardProgram(String slug) {
    for (final path in <String>[
      'program-catalog.v1.json',
      for (final name in <String>['cnt5a', 'cnt5b', 'cnt5c', 'cnt5d'])
        'programs/$name.v2.json',
    ]) {
      for (final p in (read(path)['programs'] as List<dynamic>)) {
        if ((p as Map<String, dynamic>)['slug'] == slug) return p;
      }
    }
    throw StateError('no programme $slug');
  }

  test('dumbbell-30-beginner reads its DR12 release (dr12b)', () {
    final content = AzmContent.load();
    final rerelease =
        (read('programs/dr12b.v2.json')['program_rereleases'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .firstWhere((p) => p['slug'] == 'dumbbell-30-beginner');
    expect(
      content.programReleaseId('dumbbell-30-beginner'),
      rerelease['release_id'],
    );
    expect(
      content.programReleaseId('dumbbell-30-beginner'),
      isNot(baseOrShardProgram('dumbbell-30-beginner')['release_id']),
    );
    expect(
      content.programTitle('dumbbell-30-beginner', 'en'),
      (rerelease['translations'] as Map<String, dynamic>)['en']['title'],
    );
    final listing = content
        .programListings('en')
        .firstWhere(
          (l) =>
              l.release.id == content.programReleaseId('dumbbell-30-beginner'),
        );
    final ordinals = <int>{
      for (final d in listing.release.days)
        (d.weekNumber - 1) * 7 + d.dayNumber,
    };
    expect(ordinals.reduce((a, b) => a > b ? a : b), 30);
    expect(
      <int>[
        for (var o = 1; o <= 30; o++)
          if (!ordinals.contains(o)) o,
      ],
      <int>[4, 11, 18, 25],
    );
  });

  test('area workouts read their DR12 titles (dr12a)', () {
    final content = AzmContent.load();
    for (final w
        in (read('programs/dr12a.v2.json')['rereleases'] as List<dynamic>)
            .cast<Map<String, dynamic>>()) {
      for (final locale in <String>['ar', 'en']) {
        expect(
          content.workoutTitle(w['slug'] as String, locale),
          (w['translations'] as Map<String, dynamic>)[locale]['title'],
          reason: '${w['slug']} ($locale)',
        );
      }
    }
  });

  test('a staged shard is left out', () {
    final copy = Directory.systemTemp.createTempSync('cb1_content');
    addTearDown(() => copy.deleteSync(recursive: true));
    for (final entity in Directory(root).listSync(recursive: true)) {
      if (entity is! File) continue;
      // Windows lists `programs\dr12b.v2.json`; compare with `/`.
      final relative = entity.path
          .substring(root.length + 1)
          .replaceAll(r'\', '/');
      final target = File('${copy.path}/$relative')
        ..parent.createSync(recursive: true);
      if (relative == 'programs/dr12b.v2.json') {
        final doc = read(relative)..['staged'] = true;
        target.writeAsStringSync(json.encode(doc));
      } else {
        entity.copySync(target.path);
      }
    }
    final content = AzmContent.load(root: copy.path);
    expect(
      content.programReleaseId('dumbbell-30-beginner'),
      baseOrShardProgram('dumbbell-30-beginner')['release_id'],
    );
    // dr12a is still applied.
    expect(
      content.programReleaseId('full-body-28'),
      isNot(baseOrShardProgram('full-body-28')['release_id']),
    );
  });
}
