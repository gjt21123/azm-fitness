import 'dart:io';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/media/media_disk_cache.dart';
import 'package:azm_app/core/media/media_resolver.dart';
import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/media/media_variant.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/workout/presentation/workout_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_media_slot_source.dart';

/// MEDIA1 (RFC-0011 §C.5): the app's resolver reaches every [AzmMediaSlot]
/// through Riverpod; until a file is bound and cached the slot is DR2's
/// light placeholder.
void main() {
  const figure = AzmMediaFigure.asset(
    'assets/exercise_media/placeholder_push_up.svg',
  );

  final source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{
    'banner-1': const <MediaSlotFile>[
      MediaSlotFile(
        variant: ModelVariant.neutral,
        role: 'banner',
        objectPath: 'content/section/banner-1/neutral/banner-v01.webp',
        kind: MediaKind.image,
      ),
    ],
    'ex-1': const <MediaSlotFile>[
      MediaSlotFile(
        variant: ModelVariant.female,
        role: 'poster',
        objectPath: 'ex1/f/poster',
        kind: MediaKind.image,
      ),
      MediaSlotFile(
        variant: ModelVariant.female,
        role: 'primary_video',
        objectPath: 'ex1/f/loop',
        kind: MediaKind.video,
      ),
    ],
  });

  List<Override> bound({bool loops = false}) => <Override>[
    mediaSlotSourceProvider.overrideWithValue(source),
    mediaCacheProvider.overrideWithValue(InMemoryMediaCache()),
    mediaDownloaderProvider.overrideWithValue(
      (url) async => Uint8List.fromList(<int>[1]),
    ),
    mediaModelVariantProvider.overrideWithValue(ModelVariant.female),
    mediaPictureBuilderProvider.overrideWithValue(
      (context, media, onError) =>
          ColoredBox(key: Key('picture-${media.slot.role}'), color: Colors.red),
    ),
    if (loops)
      mediaLoopBuilderProvider.overrideWithValue(
        (context, File file) =>
            const ColoredBox(key: Key('picture-loop'), color: Colors.green),
      ),
  ];

  Widget host(
    Widget child, {
    List<Override> overrides = const <Override>[],
    bool reduceMotion = false,
  }) => ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 800),
        disableAnimations: reduceMotion,
      ),
      child: MaterialApp(
        home: Center(child: SizedBox(width: 200, height: 120, child: child)),
      ),
    ),
  );

  Future<void> land(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  testWidgets('nothing bound (the mock source): the light slot, no read', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.section('banner-1'),
          figure: figure,
        ),
      ),
    );
    await land(tester);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a bound banner replaces the figure once cached; the light '
      'scrim (DR2-F04) is drawn over the picture only', (tester) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.section('banner-1'),
          figure: figure,
          scrim: AzmMediaSlot.lightBannerScrim,
        ),
        overrides: bound(),
      ),
    );
    // First frame: the placeholder, no scrim.
    expect(find.byType(SvgPicture), findsOneWidget);
    bool scrimShown() => tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .any(
          (box) =>
              (box.decoration as BoxDecoration?)?.gradient ==
              AzmMediaSlot.lightBannerScrim,
        );
    expect(scrimShown(), isFalse);
    await land(tester);
    expect(find.byKey(const Key('picture-banner')), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    expect(scrimShown(), isTrue);
  });

  testWidgets('a caller child still wins over the resolver', (tester) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.section('banner-1'),
          figure: figure,
          child: SizedBox(key: Key('caller')),
        ),
        overrides: bound(),
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('caller')), findsOneWidget);
    expect(find.byKey(const Key('picture-banner')), findsNothing);
  });

  testWidgets('the fallback (a release image) shows only without a slot', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.exercise('ex-none'),
          figure: figure,
          fallback: SizedBox(key: Key('release-image')),
        ),
        overrides: bound(),
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('release-image')), findsOneWidget);
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.exercise('ex-1', role: AzmMediaRole.poster),
          figure: figure,
          fallback: SizedBox(key: Key('release-image')),
        ),
        overrides: bound(),
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('picture-poster')), findsOneWidget);
    expect(find.byKey(const Key('release-image')), findsNothing);
  });

  testWidgets('the player loop plays; with reduce motion the poster shows', (
    tester,
  ) async {
    const loop = AzmMediaKey.exercise('ex-1', role: AzmMediaRole.loop);
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(mediaKey: loop, figure: figure),
        overrides: bound(loops: true),
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('picture-loop')), findsOneWidget);

    await tester.pumpWidget(
      host(
        const AzmMediaSlot(mediaKey: loop, figure: figure),
        overrides: bound(loops: true),
        reduceMotion: true,
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('picture-loop')), findsNothing);
    expect(find.byKey(const Key('picture-poster')), findsOneWidget);
  });

  testWidgets('no decoder in this build: the loop slot shows the poster', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          mediaKey: AzmMediaKey.exercise('ex-1', role: AzmMediaRole.loop),
          figure: figure,
        ),
        overrides: bound(),
      ),
    );
    await land(tester);
    expect(find.byKey(const Key('picture-poster')), findsOneWidget);
  });

  group('Workout settings › Gender › Exercise model (D-061 Q-5)', () {
    Future<InMemoryMediaVariantStore> pump(
      WidgetTester tester,
      Locale locale, {
      AzmGender? gender,
    }) async {
      final store = InMemoryMediaVariantStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            mediaVariantStoreProvider.overrideWithValue(store),
            deviceProfileControllerProvider.overrideWith(
              () => _FixedProfile(DeviceProfile(gender: gender)),
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            theme: AzmTheme.light(locale: locale),
            home: const WorkoutProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return store;
    }

    String valueText(WidgetTester tester) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('workout-profile-media-model')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .join('|');

    testWidgets('English: female by default; a choice is stored on the '
        'device', (tester) async {
      final store = await pump(tester, const Locale('en'));
      expect(find.text('Exercise model'), findsOneWidget);
      expect(
        find.text('Who shows the exercises. Kept on this device only.'),
        findsOneWidget,
      );
      expect(valueText(tester), contains('Female'));
      await tester.tap(find.byKey(const Key('workout-profile-media-model')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-media-model-male')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('settings-dialog-set')));
      await tester.pumpAndSettle();
      expect(valueText(tester), contains('Male'));
      expect(store.stored, MediaModelChoice.male);
    });

    testWidgets('Arabic RTL: follows the onboarding gender', (tester) async {
      await pump(tester, const Locale('ar'), gender: AzmGender.male);
      expect(find.text('نموذج التمارين'), findsOneWidget);
      expect(valueText(tester), contains('ذكر'));
      final direction = Directionality.of(
        tester.element(find.byKey(const Key('workout-profile-media-model'))),
      );
      expect(direction, TextDirection.rtl);
    });
  });
}

class _FixedProfile extends DeviceProfileController {
  _FixedProfile(this.profile);

  final DeviceProfile profile;

  @override
  DeviceProfile build() => profile;
}
