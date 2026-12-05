// Regenerates the bundled `bundled_placeholder` assets and their registry
// from the frozen launch catalog.
//
//   dart run tool/generate_placeholder_media.dart
//
// `media_assets.storage_provider = 'bundled_placeholder'` tells the client to
// load the bundled asset named by `placeholder_key`, and S11 froze that key as
// `placeholder_<slug with '-' replaced by '_'>` for all 30 launch exercises
// (`backend/content/exercise-catalog.v1.json`, `media.placeholder_key_rule`,
// and `contracts/backend/data-access.v1.md`, "Media naming"). Before S12 the
// app bundled two of them, so 28 exercises rendered a generic icon on the real
// catalog.
//
// The marks are deliberately abstract and monochrome: they are development
// placeholders, not exercise illustrations, and they must never be mistaken
// for the proprietary media that replaces them outside development. Being
// monochrome, they are tinted by the theme at render time and work in both
// light and dark. Being derived from the key, they are stable across runs and
// visually distinct from each other.
//
// `test/features/catalog/presentation/placeholder_media_test.dart` fails if the
// registry, the files on disk and the frozen content list ever disagree, so a
// content change that adds an exercise cannot silently ship without its asset.
//
// CL1a (RFC-0009 §F): content v2 keys a release's single placeholder
// `placeholder_<library_area>_<library_kind>`, so 8 areas x 3 kinds give 24
// generic figures in `assets/placeholders/`, plus one neutral figure that
// any key this build does not know resolves to. The 30 per-slug keys above
// keep resolving until their release 2.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

const String _contentPath = '../backend/content/exercise-catalog.v1.json';
const String _assetDir = 'assets/exercise_media';
const String _genericDir = 'assets/placeholders';
const String _neutralKey = 'placeholder_neutral';

/// `public.exercise_area` (data-access 1.8.0), in the library's tile order
/// plus `full_body`.
const List<String> genericAreas = <String>[
  'abs',
  'chest',
  'back',
  'arm',
  'shoulder',
  'leg',
  'glute',
  'full_body',
];

/// `public.custom_library_kind`.
const List<String> genericKinds = <String>['training', 'warmup', 'stretch'];
const String _registryPath =
    'lib/features/catalog/domain/placeholder_media.dart';

void main() {
  final content =
      jsonDecode(File(_contentPath).readAsStringSync()) as Map<String, dynamic>;
  final exercises = (content['exercises'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final keys =
      exercises
          .map((e) => placeholderKeyFor(e['slug'] as String))
          .toList(growable: false)
        ..sort();

  Directory(_assetDir).createSync(recursive: true);
  for (final existing in Directory(_assetDir).listSync().whereType<File>()) {
    existing.deleteSync();
  }
  for (final key in keys) {
    File('$_assetDir/$key.svg').writeAsStringSync(_svgFor(key));
  }
  final genericKeys = <String>[
    for (final area in genericAreas)
      for (final kind in genericKinds) 'placeholder_${area}_$kind',
  ];
  Directory(_genericDir).createSync(recursive: true);
  for (final existing in Directory(_genericDir).listSync().whereType<File>()) {
    existing.deleteSync();
  }
  for (final key in genericKeys) {
    File('$_genericDir/$key.svg').writeAsStringSync(
      _svgFor(key, kind: key.substring(key.lastIndexOf('_') + 1)),
    );
  }
  File('$_genericDir/$_neutralKey.svg')
      .writeAsStringSync(_svgFor(_neutralKey, neutral: true));
  File(_registryPath)
      .writeAsStringSync(_registrySource(keys, content, genericKeys));
  stdout.writeln(
    'wrote ${keys.length} per-slug and ${genericKeys.length} generic '
    'placeholder assets, the neutral figure and the registry',
  );
}

/// The frozen rule, kept in one place so the generator and the test agree.
String placeholderKeyFor(String slug) =>
    'placeholder_${slug.replaceAll('-', '_')}';

/// A stable 32-bit hash of the key. Only the shape of the mark depends on it.
int _hash(String key) {
  var hash = 2166136261;
  for (final unit in key.codeUnits) {
    hash = (hash ^ unit) * 16777619;
    hash &= 0xffffffff;
  }
  return hash;
}

/// An abstract figure: a head, a torso, two arms and two legs, whose angles
/// come from the hash. No text, so no font dependency. A generic figure adds
/// its [kind]'s mark (warm-up: motion lines; stretch: a dashed arc); the
/// [neutral] figure stands with its arms down.
String _svgFor(String key, {String? kind, bool neutral = false}) {
  final hash = neutral ? 0 : _hash(key);
  int angle(int shift, int spread, int base) =>
      base + ((hash >> shift) & 0xff) % spread;

  const cx = 60.0;
  // SVG y grows downward, so 180-360 points up and 0-180 points down: arms
  // sweep through the upper half and legs through the lower one, which keeps
  // every generated mark readable as a figure.
  final armLeft = neutral ? 120 : angle(0, 90, 170);
  final armRight = neutral ? 60 : angle(8, 90, 280);
  final legLeft = neutral ? 100 : angle(16, 50, 95);
  final legRight = neutral ? 80 : angle(24, 50, 35);

  ({double x, double y}) point(double ox, double oy, int degrees, double len) {
    final radians = degrees * math.pi / 180.0;
    return (x: ox + len * math.cos(radians), y: oy + len * math.sin(radians));
  }

  final shoulder = point(cx, 52, 0, 0);
  final leftHand = point(cx, 52, armLeft, 26);
  final rightHand = point(cx, 52, armRight, 26);
  final hip = (x: cx, y: 78.0);
  final leftFoot = point(hip.x, hip.y, legLeft, 28);
  final rightFoot = point(hip.x, hip.y, legRight, 28);

  String f(double value) => value.toStringAsFixed(1);
  final source = kind == null && !neutral
      ? 'the frozen\n       launch catalog'
      : 'RFC-0009 §F\n       (CL1a)';
  final mark = switch (kind) {
    'warmup' =>
      '''
  <g fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round">
    <line x1="92" y1="22" x2="104" y2="22"/>
    <line x1="88" y1="30" x2="104" y2="30"/>
    <line x1="92" y1="38" x2="104" y2="38"/>
  </g>
''',
    'stretch' =>
      '''
  <path d="M 24 96 A 44 44 0 0 1 96 96" fill="none" stroke="currentColor" stroke-width="3" stroke-dasharray="6 6" stroke-linecap="round"/>
''',
    _ => '',
  };

  return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="120" height="120" role="img">
  <!-- Generated by tool/generate_placeholder_media.dart from $source. Development placeholder for "$key"; not artwork. -->
  <rect x="4" y="4" width="112" height="112" rx="18" fill="none" stroke="currentColor" stroke-opacity="0.25" stroke-width="2"/>
  <circle cx="${f(cx)}" cy="34" r="9" fill="none" stroke="currentColor" stroke-width="4"/>
  <g fill="none" stroke="currentColor" stroke-width="4" stroke-linecap="round">
    <line x1="${f(shoulder.x)}" y1="52" x2="${f(hip.x)}" y2="${f(hip.y)}"/>
    <line x1="${f(shoulder.x)}" y1="52" x2="${f(leftHand.x)}" y2="${f(leftHand.y)}"/>
    <line x1="${f(shoulder.x)}" y1="52" x2="${f(rightHand.x)}" y2="${f(rightHand.y)}"/>
    <line x1="${f(hip.x)}" y1="${f(hip.y)}" x2="${f(leftFoot.x)}" y2="${f(leftFoot.y)}"/>
    <line x1="${f(hip.x)}" y1="${f(hip.y)}" x2="${f(rightFoot.x)}" y2="${f(rightFoot.y)}"/>
  </g>
$mark</svg>
''';
}

String _registrySource(
  List<String> keys,
  Map<String, dynamic> content,
  List<String> genericKeys,
) {
  final version = content['content_version'];
  final entries = keys
      .map((key) => "  '$key': '$_assetDir/$key.svg',")
      .join('\n');
  final generic = genericKeys
      .map((key) => "  '$key': '$_genericDir/$key.svg',")
      .join('\n');
  return '''
// GENERATED by tool/generate_placeholder_media.dart. Do not edit by hand.
//
// One entry per `placeholder_key` in the frozen launch catalog
// (`backend/content/exercise-catalog.v1.json`, content version $version).
// plus the 24 generic `placeholder_<library_area>_<library_kind>` figures of
// content v2 (RFC-0009 §F, CL1a). `bundled_placeholder` media is resolved
// through these maps and never by composing the asset path from the key at
// the call site; a key this build does not know resolves to the one neutral
// figure (RFC-0009 §F), so a catalog ahead of the app still shows a figure.
library;

/// Per-slug `placeholder_key` -> bundled asset path (content 1.1.0).
const Map<String, String> kBundledPlaceholderAssets = <String, String>{
$entries
};

/// Generic `placeholder_<library_area>_<library_kind>` -> bundled asset path.
const Map<String, String> kGenericPlaceholderAssets = <String, String>{
$generic
};

/// The figure any unknown key resolves to.
const String kNeutralPlaceholderAsset = '$_genericDir/$_neutralKey.svg';

/// The bundled asset for [placeholderKey]: its per-slug figure, else its
/// generic figure, else the neutral figure; null only without a key.
String? bundledPlaceholderAsset(String? placeholderKey) =>
    placeholderKey == null
    ? null
    : kBundledPlaceholderAssets[placeholderKey] ??
          kGenericPlaceholderAssets[placeholderKey] ??
          kNeutralPlaceholderAsset;
''';
}
