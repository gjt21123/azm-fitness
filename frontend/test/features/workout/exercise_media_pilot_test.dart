import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// ART1 (D-046 pilot): every hand-authored illustration under
/// `assets/exercise_media/pilot/` is bundled and parses with `flutter_svg`.
/// The pilot is not wired into the app's content (SF4i decides that later);
/// this only proves the files are valid, self-contained and within the size
/// budget (docs/design/art-pilot/STYLE.md).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String folder = 'assets/exercise_media/pilot/';
  const List<String> stems = <String>[
    'bodyweight_squat',
    'push_up',
    'plank',
    'forward_lunge',
    'jumping_jack',
    'crunch',
  ];
  const List<String> variants = <String>['male', 'female'];

  late List<String> assets;

  setUpAll(() async {
    final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
      rootBundle,
    );
    assets =
        manifest
            .listAssets()
            .where((String path) => path.startsWith(folder))
            .toList()
          ..sort();
  });

  test('each exercise and variant has a loop, a poster and 2-4 keyframes', () {
    for (final String stem in stems) {
      for (final String variant in variants) {
        final String base = '${folder}pilot_${stem}_$variant';
        expect(assets, contains('${base}_loop.svg'));
        expect(assets, contains('${base}_poster.svg'));
        final int keys = assets
            .where((String path) => path.startsWith('${base}_key'))
            .length;
        expect(keys, inInclusiveRange(2, 4), reason: base);
      }
    }
  });

  test(
    'every pilot SVG parses at 512 x 512 and stays self-contained',
    () async {
      expect(assets, isNotEmpty);
      int total = 0;
      for (final String path in assets) {
        final String svg = await rootBundle.loadString(path);
        total += svg.length;
        expect(svg.length, lessThan(60 * 1024), reason: path);
        expect(svg, isNot(contains('<image')), reason: path);
        expect(svg, isNot(contains('href')), reason: path);
        expect(svg, isNot(contains('font')), reason: path);

        final PictureInfo info = await vg.loadPicture(
          SvgStringLoader(svg),
          null,
        );
        expect(info.size.width, 512, reason: path);
        expect(info.size.height, 512, reason: path);
        info.picture.dispose();
      }
      expect(total, lessThan(2 * 1024 * 1024));
    },
  );
}
