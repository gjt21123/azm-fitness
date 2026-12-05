import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:azm_app/core/media/media_disk_cache.dart';
import 'package:azm_app/core/media/media_pilot.dart';
import 'package:azm_app/core/media/media_resolver.dart';
import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/media/media_slot_source.dart';
import 'package:azm_app/core/media/media_variant.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_media_slot_source.dart';

MediaSlotFile file(
  ModelVariant variant,
  String role, {
  String? path,
  MediaKind kind = MediaKind.image,
}) => MediaSlotFile(
  variant: variant,
  role: role,
  objectPath: path ?? 'x/${variant.name}/$role-v01',
  kind: kind,
);

Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('candidateFiles (RFC-0011 §C.5 order)', () {
    final rows = <MediaSlotFile>[
      file(ModelVariant.neutral, 'poster'),
      file(ModelVariant.female, 'poster'),
      file(ModelVariant.male, 'poster'),
      file(ModelVariant.female, 'thumbnail'),
      file(ModelVariant.female, 'primary_video', kind: MediaKind.video),
    ];

    test('viewer variant, then neutral; never the other variant', () {
      final out = candidateFiles(
        rows,
        role: AzmMediaRole.poster,
        variant: ModelVariant.male,
        motion: false,
      );
      expect(out.map((f) => '${f.variant.name}/${f.role}'), <String>[
        'male/poster',
        'neutral/poster',
      ]);
    });

    test('a loop with motion: video, then poster, then thumbnail', () {
      final out = candidateFiles(
        rows,
        role: AzmMediaRole.loop,
        variant: ModelVariant.female,
        motion: true,
      );
      expect(out.first.isVideo, isTrue);
      expect(out.map((f) => f.role), <String>[
        'primary_video',
        'poster',
        'poster',
        'thumbnail',
      ]);
    });

    test(
      'reduce motion (or no decoder): the loop slot asks for its poster',
      () {
        expect(mediaMayMove(reduceMotion: true, canPlayLoops: true), isFalse);
        expect(mediaMayMove(reduceMotion: false, canPlayLoops: false), isFalse);
        expect(mediaMayMove(reduceMotion: false, canPlayLoops: true), isTrue);
        final out = candidateFiles(
          rows,
          role: AzmMediaRole.loop,
          variant: ModelVariant.female,
          motion: false,
        );
        expect(out.any((f) => f.isVideo), isFalse);
        expect(out.first.role, 'poster');
      },
    );

    test('content roles have no stand-in; nothing bound is empty', () {
      expect(
        candidateFiles(
          rows,
          role: AzmMediaRole.hero,
          variant: ModelVariant.female,
          motion: false,
        ),
        isEmpty,
      );
      expect(
        candidateFiles(
          const <MediaSlotFile>[],
          role: AzmMediaRole.thumbnail,
          variant: ModelVariant.female,
          motion: false,
        ),
        isEmpty,
      );
    });

    test('wire roles match both slot enums', () {
      expect(AzmMediaRole.values.map(wireRoleOf), <String>[
        'hero',
        'card_figure',
        'row_image',
        'banner',
        'thumbnail',
        'poster',
        'primary_video',
      ]);
    });

    test('a slot row with its asset embed decodes', () {
      final slot = MediaSlotFile.fromRow(<String, dynamic>{
        'media_role': 'hero',
        'model_variant': 'neutral',
        'asset': <String, dynamic>{
          'object_path': 'content/workout/abs-beginner/neutral/hero-v01.webp',
          'media_kind': 'image',
          'mime_type': 'image/webp',
        },
      });
      expect(slot?.role, 'hero');
      expect(slot?.variant, ModelVariant.neutral);
      expect(slot?.kind, MediaKind.image);
      expect(
        MediaSlotFile.fromRow(<String, dynamic>{'media_role': 'hero'}),
        isNull,
      );
      expect(MediaSlotFile.fromRow(slot!.toJson()), slot);
    });

    test('the select strings follow data-access 1.8.0 and 1.12.0', () {
      expect(SupabaseMediaSlotSource.exerciseSelect, contains('exercise_id'));
      expect(
        SupabaseMediaSlotSource.contentSelect,
        'workout_id,program_id,section_id,media_role,model_variant,'
        'asset:media_assets(object_path,media_kind,mime_type)',
      );
    });
  });

  group('MediaResolverController', () {
    const key = AzmMediaKey.exercise('ex-1', role: AzmMediaRole.poster);
    late FakeMediaSlotSource source;
    late InMemoryMediaCache cache;
    late List<String> downloads;
    var variant = ModelVariant.female;

    MediaResolverController controller({bool loops = false}) =>
        MediaResolverController(
          source: source,
          cache: cache,
          variant: () => variant,
          canPlayLoops: loops,
          download: (url) async {
            downloads.add(url);
            if (source.offline) throw const SocketException('offline');
            return Uint8List.fromList(<int>[1, 2, 3]);
          },
        );

    setUp(() {
      variant = ModelVariant.female;
      source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{
        'ex-1': <MediaSlotFile>[
          file(ModelVariant.female, 'poster', path: 'ex1/f/poster'),
          file(ModelVariant.male, 'poster', path: 'ex1/m/poster'),
          file(
            ModelVariant.female,
            'primary_video',
            path: 'ex1/f/loop',
            kind: MediaKind.video,
          ),
        ],
        'ex-2': <MediaSlotFile>[
          file(ModelVariant.neutral, 'poster', path: 'ex2/n/poster'),
        ],
      });
      cache = InMemoryMediaCache();
      downloads = <String>[];
    });

    test('an empty source answers null and reads nothing', () {
      final c = MediaResolverController(
        source: const EmptyMediaSlotSource(),
        cache: cache,
        variant: () => variant,
      );
      expect(c.resolve(key), isNull);
      expect(cache.entries, isEmpty);
    });

    test('null first (placeholder), then the cached file after one batched '
        'read and one download', () async {
      final c = controller();
      var notified = 0;
      c.addListener(() => notified++);
      expect(c.resolve(key), isNull);
      expect(
        c.resolve(
          const AzmMediaKey.exercise('ex-2', role: AzmMediaRole.poster),
        ),
        isNull,
      );
      await settle();
      expect(source.reads, hasLength(1));
      expect(source.reads.single.$2, <String>['ex-1', 'ex-2']);
      // The rows landed; the next resolve starts the download.
      expect(c.resolve(key), isNull);
      await settle();
      final media = c.resolve(key);
      expect(media?.slot.objectPath, 'ex1/f/poster');
      expect(source.signed, <String>['ex1/f/poster']);
      expect(cache.entries.keys, contains('ex1/f/poster'));
      expect(notified, greaterThan(0));
      // Cached: no second download.
      c.resolve(key);
      await settle();
      expect(downloads, hasLength(1));
    });

    test('the viewer variant picks the file; a change re-picks', () async {
      final c = controller();
      c.resolve(key);
      await settle();
      c.resolve(key);
      await settle();
      variant = ModelVariant.male;
      c.variantChanged();
      expect(c.resolve(key), isNull); // male not cached yet
      await settle();
      expect(c.resolve(key)?.slot.objectPath, 'ex1/m/poster');
    });

    test('offline: last known rows from the index and a cached poster show; '
        'nothing errors', () async {
      final online = controller();
      online.resolve(key);
      await settle();
      online.resolve(key);
      await settle();
      expect(cache.index, isNotNull);
      final saved = jsonDecode(cache.index!) as Map<String, dynamic>;
      expect(saved.keys, contains('exercise|ex-1'));

      source.offline = true;
      final offline = controller();
      await settle(); // index loaded
      // The first answer is the placeholder while the disk lookup runs.
      expect(offline.resolve(key), isNull);
      await settle();
      final media = offline.resolve(key);
      expect(media?.slot.objectPath, 'ex1/f/poster');
      // A loop slot offline, with only the poster cached: the poster (the
      // loop's download fails, the poster is found on disk).
      final loop = controller(loops: true);
      const loopKey = AzmMediaKey.exercise('ex-1', role: AzmMediaRole.loop);
      await settle();
      loop.resolve(loopKey);
      await settle();
      loop.resolve(loopKey);
      await settle();
      expect(
        loop
            .resolve(
              const AzmMediaKey.exercise('ex-1', role: AzmMediaRole.loop),
            )
            ?.slot
            .objectPath,
        'ex1/f/poster',
      );
      await settle();
      // An uncached subject offline stays the placeholder.
      expect(
        offline.resolve(
          const AzmMediaKey.exercise('ex-9', role: AzmMediaRole.poster),
        ),
        isNull,
      );
    });

    test('a loop plays when a decoder exists; reduce motion asks for the '
        'poster', () async {
      final c = controller(loops: true);
      const loop = AzmMediaKey.exercise('ex-1', role: AzmMediaRole.loop);
      c.resolve(loop);
      await settle();
      c.resolve(loop);
      await settle();
      expect(c.resolve(loop)?.isLoop, isTrue);
      final still = c.resolve(loop, reduceMotion: true);
      expect(still, isNull); // the poster is fetched now, not the loop
      await settle();
      expect(
        c.resolve(loop, reduceMotion: true)?.slot.objectPath,
        'ex1/f/poster',
      );
      // Without a decoder the loop is never chosen.
      final noDecoder = controller();
      await settle();
      expect(noDecoder.resolve(loop)?.isLoop ?? false, isFalse);
    });

    test('prefetch: one read, files in item order, next item first', () async {
      final c = controller();
      await c.prefetchExercises(<String>['ex-2', 'ex-1', 'ex-2']);
      expect(source.reads.single.$2, <String>['ex-2', 'ex-1']);
      expect(source.signed, <String>['ex2/n/poster', 'ex1/f/poster']);
    });

    test('prefetch with a decoder: the loop and its poster', () async {
      final c = controller(loops: true);
      await c.prefetchExercises(<String>['ex-1']);
      expect(source.signed, <String>['ex1/f/loop', 'ex1/f/poster']);
    });

    test('a broken file falls back; clear() empties the cache', () async {
      final c = controller();
      c.resolve(key);
      await settle();
      c.resolve(key);
      await settle();
      c.markBroken('ex1/f/poster');
      expect(c.resolve(key), isNull);
      await c.clear();
      expect(cache.clears, 1);
      expect(cache.entries, isEmpty);
    });
  });

  group('model variant (D-061 Q-5)', () {
    test('default: the onboarding gender, else female', () {
      expect(defaultMediaModel(null), MediaModelChoice.female);
      expect(defaultMediaModel(AzmGender.female), MediaModelChoice.female);
      expect(defaultMediaModel(AzmGender.male), MediaModelChoice.male);
      expect(MediaModelChoice.male.variant, ModelVariant.male);
    });

    test('an explicit choice wins over the default and is stored on the '
        'device', () async {
      final store = InMemoryMediaVariantStore();
      final container = ProviderContainer(
        overrides: <Override>[
          mediaVariantStoreProvider.overrideWithValue(store),
          deviceProfileControllerProvider.overrideWith(
            _MaleProfileController.new,
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(mediaModelVariantProvider), ModelVariant.male);
      await container
          .read(mediaModelChoiceControllerProvider.notifier)
          .select(MediaModelChoice.female);
      expect(container.read(mediaModelVariantProvider), ModelVariant.female);
      expect(store.stored, MediaModelChoice.female);
    });

    test('a stored choice is restored', () async {
      final container = ProviderContainer(
        overrides: <Override>[
          mediaVariantStoreProvider.overrideWithValue(
            InMemoryMediaVariantStore(MediaModelChoice.male),
          ),
          deviceProfileControllerProvider.overrideWith(
            _EmptyProfileController.new,
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(mediaModelProvider), MediaModelChoice.female);
      await settle();
      expect(container.read(mediaModelProvider), MediaModelChoice.male);
    });
  });

  group('DiskMediaCache', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('azm_media'));
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('put, lookup by object path, index, clear', () async {
      final cache = DiskMediaCache(root: () async => root);
      expect(
        await cache.lookup('a/b-v01.webp', MediaCacheBucket.images),
        isNull,
      );
      final written = await cache.put(
        'a/b-v01.webp',
        MediaCacheBucket.images,
        Uint8List.fromList(<int>[1, 2, 3]),
      );
      expect(written.path, endsWith('images/a__b-v01.webp'));
      final hit = await cache.lookup('a/b-v01.webp', MediaCacheBucket.images);
      expect(await hit?.readAsBytes(), <int>[1, 2, 3]);
      await cache.writeIndex('{}');
      expect(await cache.readIndex(), '{}');
      await cache.clear();
      expect(root.existsSync(), isFalse);
    });

    test('LRU eviction keeps the bucket within its budget', () async {
      final dir = Directory('${root.path}/images')..createSync();
      final old = File('${dir.path}/old')..writeAsBytesSync(List.filled(60, 0));
      old.setLastModifiedSync(DateTime(2020));
      final mid = File('${dir.path}/mid')..writeAsBytesSync(List.filled(60, 0));
      mid.setLastModifiedSync(DateTime(2021));
      final fresh = File('${dir.path}/new')
        ..writeAsBytesSync(List.filled(60, 0));
      await DiskMediaCache.evict(dir, 130, keep: fresh.path);
      expect(old.existsSync(), isFalse);
      expect(mid.existsSync(), isTrue);
      expect(fresh.existsSync(), isTrue);
    });

    test('budgets are RFC-0011 §C.5', () {
      expect(MediaCacheBucket.loops.budgetBytes, 150 * 1024 * 1024);
      expect(MediaCacheBucket.images.budgetBytes, 30 * 1024 * 1024);
    });
  });

  test('DR2-F04: both light scrims keep the muted text at 4.5:1 over a '
      'black photo', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final scrim in <Gradient>[
      AzmMediaSlot.lightBannerScrim,
      AzmMediaSlot.lightFootScrim,
    ]) {
      final under = Color.alphaBlend(
        scrim.colors.first,
        const Color(0xFF000000),
      );
      expect(ratio(const Color(0xFF6E6E6E), under), greaterThanOrEqualTo(4.5));
      expect(ratio(const Color(0xFF6B6B6B), under), greaterThanOrEqualTo(4.5));
    }
  });

  group('ART3 pilot (development flag)', () {
    test('off by default: nothing is wired', () {
      expect(kAzmMediaPilot, isFalse);
      expect(
        pilotStillAsset(
          'push-up',
          variant: ModelVariant.female,
          role: AzmMediaRole.poster,
        ),
        isNull,
      );
    });

    testWidgets('with the flag, every wired still is bundled', (tester) async {
      for (final entry in kPilotStills.entries) {
        for (final variant in <ModelVariant>[
          ModelVariant.female,
          ModelVariant.male,
        ]) {
          for (final role in <AzmMediaRole>[
            AzmMediaRole.poster,
            AzmMediaRole.thumbnail,
            AzmMediaRole.loop,
          ]) {
            final path = pilotStillAsset(
              entry.key,
              variant: variant,
              role: role,
              enabled: true,
            );
            expect(path, isNotNull);
            expect(path, isNot(contains('uncovered')));
            final data = await tester.runAsync(() => rootBundle.load(path!));
            expect(data!.lengthInBytes, greaterThan(0), reason: path);
          }
        }
      }
      expect(
        pilotStillAsset(
          'no-such-move',
          variant: ModelVariant.female,
          role: AzmMediaRole.poster,
          enabled: true,
        ),
        isNull,
      );
    });
  });
}

class _MaleProfileController extends DeviceProfileController {
  @override
  DeviceProfile build() => const DeviceProfile(gender: AzmGender.male);
}

class _EmptyProfileController extends DeviceProfileController {
  @override
  DeviceProfile build() => const DeviceProfile();
}
