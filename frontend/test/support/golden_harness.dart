import 'dart:convert' show json;
import 'dart:typed_data' show ByteData;

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart' show WidgetTester, addTearDown;

/// DR1 (D-060 Q2): the two phone widths goldens render at.
///
/// The reference's dp values are the owner's 425 dp phone's, and apply
/// unscaled there; narrower phones shrink by `width / 425` (`AzmScale`).
/// [narrow] is the 360 dp check every golden before DR1 uses; [capture]
/// renders the 1.8.0 pack's own device (1264 × 2736 px at density 476,
/// 425 × 919.7 dp), so a golden can be laid beside a capture at the same
/// dp.
enum AzmGoldenWidth {
  narrow(Size(1080, 2340), 3),
  capture(Size(1264, 2736), 476 / 160);

  const AzmGoldenWidth(this.physicalSize, this.devicePixelRatio);

  final Size physicalSize;
  final double devicePixelRatio;

  /// The logical width, in dp.
  double get widthDp => physicalSize.width / devicePixelRatio;
}

/// Sizes [tester]'s view to [width] and resets it after the test.
void useAzmGoldenWidth(WidgetTester tester, AzmGoldenWidth width) {
  tester.view.physicalSize = width.physicalSize;
  tester.view.devicePixelRatio = width.devicePixelRatio;
  addTearDown(tester.view.reset);
}

/// Loads every font the app bundles for golden rendering: Noto Naskh Arabic
/// and Outfit (RP1, D-043; Tajawal and Inter before) and the framework's
/// `MaterialIcons`.
///
/// Scoped to the golden test files that call it from `setUpAll`: it is not a
/// project-wide `flutter_test_config.dart`, so the rest of the suite keeps
/// rendering with the deterministic test font and its layout/tap
/// expectations do not shift. An earlier attempt to apply the accepted type
/// scale through the shared `ThemeData` (not just the fonts) measurably
/// pushed controls in the S13/S15 workout player off a fixed test viewport;
/// see `docs/handoffs/SD2-shell-foundations.md`.
///
/// DS2: the font list comes from the test asset bundle's own
/// `FontManifest.json`. `flutter test` bundles `MaterialIcons-Regular.otf`
/// there because `pubspec.yaml` sets `uses-material-design: true`, so it is
/// read through `rootBundle` like the app's fonts, with no host path. Before
/// DS2 only the two text families were loaded and every `Icon` in a golden drew
/// as a tofu box, so goldens could not catch an icon defect (design audit
/// 2026-10-16).
Future<void> loadAzmGoldenFonts() async {
  final manifest = json.decode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final family = entry['family'] as String;
    final assets = <String>{
      for (final font in (entry['fonts'] as List<dynamic>))
        (font as Map<String, dynamic>)['asset'] as String,
    };
    await _loadFont(family, assets);
  }
}

Future<void> _loadFont(String family, Iterable<String> assetPaths) async {
  final loader = FontLoader(family);
  for (final path in assetPaths) {
    final data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();
}
