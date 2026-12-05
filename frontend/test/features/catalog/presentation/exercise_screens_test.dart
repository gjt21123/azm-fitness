import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:azm_app/features/catalog/presentation/exercise_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/recording_catalog_backend.dart';

void main() {
  ProviderContainer containerWith(MockBackend backend, {Locale? locale}) {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
      ],
    );
    if (locale != null) {
      container.read(localeControllerProvider.notifier).select(locale);
    }
    return container;
  }

  Widget host(Widget child, ProviderContainer container, {Locale? locale}) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale ?? AzmLocales.english,
        supportedLocales: AzmLocales.supported,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );
  }

  /// The list and the detail are long enough that the interesting widgets sit
  /// below the fold in a test viewport, so they are scrolled to first. A
  /// negative `delta` scrolls backward — needed to re-locate a widget above
  /// the current position, since a `ListView`/`Sliver` only keeps elements
  /// "onstage" (findable) near wherever the scroll offset currently is.
  Future<void> scrollTo(
    WidgetTester tester,
    Finder finder, {
    String listKey = 'catalog-results',
    double delta = 200,
  }) async {
    await tester.scrollUntilVisible(
      finder,
      delta,
      scrollable: find.descendant(
        of: find.byKey(Key(listKey)),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Search is debounced since S12, so a test has to let the timer fire.
  Future<void> settleSearch(WidgetTester tester) async {
    await tester.pump(
      AppConfig.searchDebounce + const Duration(milliseconds: 50),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('catalog searches and filters through the backend', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bodyweight squat'), findsOneWidget);
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('2 exercises'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('catalog-search')), 'push');
    await settleSearch(tester);
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Bodyweight squat'), findsNothing);
    expect(find.text('1 exercise'), findsOneWidget);

    final query = container
        .read(exerciseCatalogControllerProvider)
        .filter
        .search;
    expect(
      query,
      'push',
      reason: 'the term is sent to the backend, not applied locally',
    );
  });

  testWidgets('clearing the filters also clears the search box', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('catalog-search')), 'push');
    await settleSearch(tester);
    expect(find.text('Bodyweight squat'), findsNothing);

    await tester.tap(find.text('Clear filters'));
    await settleSearch(tester);

    // The results came back, and the box must not still read "push".
    expect(find.text('Bodyweight squat'), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const Key('catalog-search')),
    );
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('filter options come from the reference tables, not the page', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('catalog-filters')));
    await tester.pumpAndSettle();

    // `hamstrings` is on no fixture row, so a page-derived option list could
    // never offer it; the reference table does.
    expect(find.widgetWithText(FilterChip, 'Hamstrings'), findsOneWidget);
    // Every equipment code is labelled from the reference row. Before S12 the
    // four-entry switch rendered "Other" for all of them.
    expect(find.widgetWithText(FilterChip, 'Resistance band'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Other'), findsNothing);

    // Applying a filter must not remove the chips needed to change it back.
    await tester.tap(find.widgetWithText(FilterChip, 'Advanced'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Hamstrings'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Beginner'), findsOneWidget);
  });

  testWidgets('DEF-20: the body-area shortcuts carry no shared glyph', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();

    // The first four reference groups are the shortcuts; every one used to
    // carry the same `Icons.fitness_center` dumbbell.
    expect(find.text('Chest'), findsWidgets);
    expect(find.text('Back'), findsWidgets);
    expect(find.byIcon(Icons.fitness_center), findsNothing);
  });

  testWidgets('load more pages the server result without duplicates', (
    tester,
  ) async {
    final backend = RecordingCatalogBackend(rows: 30);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();

    var state = container.read(exerciseCatalogControllerProvider);
    expect(state.releases, hasLength(AppConfig.catalogPageSize));
    expect(state.total, 30);
    expect(state.hasMore, isTrue);
    expect(find.text('30 exercises'), findsOneWidget);

    await scrollTo(tester, find.text('Load more'));
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    state = container.read(exerciseCatalogControllerProvider);
    expect(state.releases, hasLength(30));
    expect(
      state.hasMore,
      isFalse,
      reason: 'the tail page completes the result',
    );
    expect(
      state.releases.map((r) => r.id).toSet(),
      hasLength(30),
      reason: 'a stable server order must not repeat a row across pages',
    );
    expect(backend.queries.map((q) => q.offset), <int>[0, 20]);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('a filter is sent to the server and resets paging', (
    tester,
  ) async {
    final backend = RecordingCatalogBackend(rows: 30);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();
    await container.read(exerciseCatalogControllerProvider.notifier).loadMore();
    await tester.pumpAndSettle();

    container
        .read(exerciseCatalogControllerProvider.notifier)
        .setDifficulty(ExerciseDifficulty.advanced);
    await tester.pumpAndSettle();

    final last = backend.queries.last;
    expect(last.difficulty, ExerciseDifficulty.advanced);
    expect(
      last.offset,
      0,
      reason: 'a new filter starts a new result, not a page',
    );

    final state = container.read(exerciseCatalogControllerProvider);
    expect(state.total, 15);
    expect(state.releases, hasLength(15));
    expect(
      state.releases.every((r) => r.difficulty == ExerciseDifficulty.advanced),
      isTrue,
      reason: 'the server applies the filter; the client does not re-filter',
    );
  });

  testWidgets('search keystrokes are coalesced into one request', (
    tester,
  ) async {
    final backend = RecordingCatalogBackend(rows: 30);
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseLibraryScreen(),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();
    final before = backend.queries.length;

    for (final term in <String>['E', 'Ex', 'Exe', 'Exercise 03']) {
      await tester.enterText(find.byKey(const Key('catalog-search')), term);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await settleSearch(tester);

    expect(
      backend.queries.length - before,
      1,
      reason: 'search now costs a round trip, so keystrokes are debounced',
    );
    // data-access 1.8.0: the term is normalised (lower-cased) like
    // `search_text` (CL1a).
    expect(backend.queries.last.normalizedSearch, 'exercise 03');
  });

  testWidgets('catalog renders its loading state', (tester) async {
    final loadingBackend = MockBackend(
      latency: const Duration(milliseconds: 100),
    );
    final loadingContainer = containerWith(loadingBackend);
    addTearDown(loadingContainer.dispose);
    await tester.pumpWidget(
      host(const ExerciseLibraryScreen(), loadingContainer),
    );
    await tester.pump();
    expect(find.text('Loading…'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('catalog renders error and empty search states', (tester) async {
    final errorBackend = MockBackend();
    errorBackend.failNextWithKind(
      MockOperation.fetchExerciseReleases,
      AzmErrorKind.network,
    );
    final errorContainer = containerWith(errorBackend);
    addTearDown(errorContainer.dispose);
    await tester.pumpWidget(
      host(const ExerciseLibraryScreen(), errorContainer),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const Key('catalog-search')),
      'does-not-exist',
    );
    await settleSearch(tester);
    expect(
      find.text('No exercises match your search or filters.'),
      findsOneWidget,
    );
  });

  testWidgets('catalog renders offline with the previously loaded rows', (
    tester,
  ) async {
    final offlineBackend = MockBackend();
    final offlineContainer = containerWith(offlineBackend);
    addTearDown(offlineContainer.dispose);
    await tester.pumpWidget(
      host(const ExerciseLibraryScreen(), offlineContainer),
    );
    await tester.pumpAndSettle();
    offlineBackend.failNextWithKind(
      MockOperation.fetchExerciseReleases,
      AzmErrorKind.network,
    );
    await offlineContainer
        .read(exerciseCatalogControllerProvider.notifier)
        .refresh();
    await tester.pumpAndSettle();
    expect(find.text('Offline. Showing saved data.'), findsOneWidget);
    expect(find.text('Bodyweight squat'), findsOneWidget);
  });

  testWidgets('detail is localized RTL and renders the real instructions', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.arabic);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseDetailScreen(
          exerciseReleaseId: '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01',
        ),
        container,
        locale: AzmLocales.arabic,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('سكوات بوزن الجسم'), findsOneWidget);

    // Gap S10-02 is closed: the steps are contract fields now, so the
    // "unavailable in this release" state must be gone.
    expect(find.text('التعليمات غير متوفرة في هذا الإصدار.'), findsNothing);
    expect(find.text('1. قف وقدماك بعرض الكتفين.'), findsOneWidget);
    expect(
      find.bySemanticsLabel('عنصر نائب مضمّن: placeholder_bodyweight_squat'),
      findsOneWidget,
    );
    await scrollTo(
      tester,
      find.text('• أبقِ الصدر مرفوعاً'),
      listKey: 'exercise-detail',
    );
    expect(find.text('• أبقِ الصدر مرفوعاً'), findsOneWidget);
    // The muscle label comes from the reference row, not from an ARB switch.
    await scrollTo(
      tester,
      find.text('الفخذ الأمامي · المؤخرة'),
      listKey: 'exercise-detail',
    );
    expect(find.text('الفخذ الأمامي · المؤخرة'), findsOneWidget);
    // SF2c (DEF-07): the alternative is named in the locale, not counted.
    final alternative = find.byKey(
      const Key('exercise-alternative-5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02'),
    );
    await scrollTo(tester, alternative, listKey: 'exercise-detail');
    expect(
      find.descendant(of: alternative, matching: find.text('تمرين الضغط')),
      findsOneWidget,
    );
    expect(find.text('تمرين بديل واحد'), findsNothing);
    // The title was scrolled past three screens ago: a `ListView`/`Sliver`
    // only keeps "onstage" (findable) the elements near the current scroll
    // position, so re-locating it needs scrolling back up (`delta: -200`)
    // first, not just a fresh `find.text` call.
    await scrollTo(
      tester,
      find.text('سكوات بوزن الجسم'),
      listKey: 'exercise-detail',
      delta: -200,
    );
    expect(
      Directionality.of(tester.element(find.text('سكوات بوزن الجسم'))),
      TextDirection.rtl,
    );
  });

  testWidgets('a release with no cues shows no coaching-cues section', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const ExerciseDetailScreen(
          exerciseReleaseId: '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02',
        ),
        container,
        locale: AzmLocales.english,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('1. Start in a plank on your palms.'), findsOneWidget);
    expect(find.text('Coaching cues'), findsNothing);
    expect(find.text('Alternatives'), findsNothing);
  });

  testWidgets('an unknown storage provider renders the unavailable state', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const Scaffold(
          body: ExerciseMediaView(
            media: ExerciseMedia(
              mediaRole: MediaRole.primaryImage,
              asset: MediaAsset(
                storageProvider: MediaStorageProvider.unknown,
                mediaKind: MediaKind.image,
                objectPath: 'exercises/x/1/primary_image.jpg',
              ),
            ),
          ),
        ),
        container,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Media is unavailable'), findsOneWidget);
  });

  testWidgets('a placeholder key this build has no asset for shows the '
      'neutral figure (RFC-0009 §F, CL1a)', (tester) async {
    final backend = MockBackend();
    final container = containerWith(backend, locale: AzmLocales.english);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      host(
        const Scaffold(
          body: ExerciseMediaView(
            media: ExerciseMedia(
              mediaRole: MediaRole.primaryImage,
              asset: MediaAsset(
                storageProvider: MediaStorageProvider.bundledPlaceholder,
                mediaKind: MediaKind.image,
                placeholderKey: 'placeholder_added_after_this_build',
              ),
            ),
          ),
        ),
        container,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Media is unavailable'), findsNothing);
    expect(
      find.bySemanticsLabel(
        'Bundled placeholder: placeholder_added_after_this_build',
      ),
      findsOneWidget,
    );
  });

  test('media resolution never persists signed URLs', () async {
    final backend = MockBackend();
    const placeholder = MediaAsset(
      storageProvider: MediaStorageProvider.bundledPlaceholder,
      placeholderKey: 'placeholder_bodyweight_squat',
      mediaKind: MediaKind.image,
    );
    const storage = MediaAsset(
      storageProvider: MediaStorageProvider.supabaseStorage,
      objectPath: 'exercises/bodyweight-squat/1/primary_image.jpg',
      mediaKind: MediaKind.image,
    );
    const unknown = MediaAsset(
      storageProvider: MediaStorageProvider.unknown,
      objectPath: 'exercises/bodyweight-squat/1/primary_image.jpg',
      mediaKind: MediaKind.image,
    );

    expect(await backend.resolveMediaUrl(placeholder), isNull);
    final signedUrl = await backend.resolveMediaUrl(storage);
    expect(
      signedUrl,
      'mock-signed://exercises%2Fbodyweight-squat%2F1%2Fprimary_image.jpg',
    );
    expect(await backend.resolveMediaUrl(placeholder), isNull);
    expect(
      await backend.resolveMediaUrl(unknown),
      isNull,
      reason: 'an unknown provider is never signed, even with an object path',
    );
  });
}
