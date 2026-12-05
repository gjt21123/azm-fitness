import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_palette.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/config/support_contact.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/home/presentation/home_week.dart';
import 'package:azm_app/features/home/presentation/weekly_goal_editor.dart';
import 'package:azm_app/features/programs/presentation/program_cards.dart';
import 'package:azm_app/features/search/presentation/search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/discover_test_helpers.dart';
import '../../support/workout_test_harness.dart';

/// The WCAG contrast ratio of [a] and [b].
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

FreeWorkoutListing _row(String slug, ExerciseDifficulty level) =>
    FreeWorkoutListing(
      workoutId: 'w-$slug',
      focus: WorkoutFocus.core,
      difficulty: level,
      sortOrder: 1,
      slug: slug,
      area: testAreaOfSlug(slug),
      workoutReleaseId: 'r-$slug',
      estimatedDurationSeconds: 600,
      title: slug,
      exerciseCount: 8,
    );

final List<FreeWorkoutListing> _rows = <FreeWorkoutListing>[
  _row('abs-beginner', ExerciseDifficulty.beginner),
  _row('arm-beginner', ExerciseDifficulty.beginner),
  _row('chest-beginner', ExerciseDifficulty.beginner),
  _row('leg-intermediate', ExerciseDifficulty.intermediate),
  _row('shoulder-back-advanced', ExerciseDifficulty.advanced),
];

/// PF4 (PARITY-AUDIT "Proposed fix rows"; D-056 PAR1-Q2, Q6, Q12; D-055
/// C19): Home, search and Discover polish against 1.8.0 `p002`, `p007`,
/// `p010`–`p012`, `p014`, `p016`, `p065`, `p087`, `p088`, `p091`, `p092`
/// and `p129`.
void main() {
  late WorkoutHarness h;
  late List<Uri> mailed;
  late bool mailOpens;
  var pumped = false;

  tearDown(() {
    if (pumped) h.dispose();
    pumped = false;
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    bool enroll = false,
    void Function(MockBackend backend)? arrange,
    List<Override> overrides = const <Override>[],
    double width = 360,
  }) async {
    pumped = true;
    mailed = <Uri>[];
    mailOpens = true;
    h = WorkoutHarness(
      overrides: <Override>[
        supportMailLauncherProvider.overrideWithValue((uri) async {
          mailed.add(uri);
          return mailOpens;
        }),
        ...overrides,
      ],
    );
    tester.view.physicalSize = Size(width * 3, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    if (enroll) await h.enroll();
    arrange?.call(h.backend);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  double top(WidgetTester tester, String key) =>
      tester.getTopLeft(find.byKey(Key(key))).dy;

  group('tokens and defaults', () {
    test('every programme colour keeps white text at 4.5:1 on both ends', () {
      // DR15: every card gradient, including personalised blue, holds AA.
      for (final gradient in AzmTokens.challengeCardGradients) {
        for (final color in gradient.colors) {
          expect(
            _contrast(AzmTokens.surface, color),
            greaterThanOrEqualTo(4.5),
            reason: '$color',
          );
        }
      }
      final pick = AzmTokens.challengeCardGradientFor('9a8b7c6d');
      expect(AzmTokens.challengeCardGradients, contains(pick));
      expect(AzmTokens.challengeCardGradientFor('9a8b7c6d'), same(pick));
    });

    test('the level hues hold 4.5:1 as text on their own tint', () {
      Color tint(Color hue, Color card) =>
          Color.alphaBlend(hue.withValues(alpha: 0.1), card);
      for (final hue in <Color>[
        AzmTokens.levelIntermediate,
        AzmTokens.levelAdvanced,
      ]) {
        expect(
          _contrast(hue, tint(hue, AzmTokens.card)),
          greaterThanOrEqualTo(4.5),
          reason: '$hue',
        );
      }
      for (final hue in <Color>[
        AzmTokens.levelIntermediateOnDark,
        AzmTokens.levelAdvancedOnDark,
      ]) {
        for (final card in <Color>[
          AzmReferencePalette.inkElevated,
          AzmDs1Palette.inkElevated,
        ]) {
          expect(
            _contrast(hue, tint(hue, card)),
            greaterThanOrEqualTo(4.5),
            reason: '$hue on $card',
          );
        }
      }
    });

    test('PAR1-Q12: Sunday when no one chose a day, in every locale', () {
      // PF5-F01 (PRG2): the locale's own first day no longer leaks in.
      expect(defaultFirstWeekday(const Locale('ar')), DateTime.sunday);
      expect(defaultFirstWeekday(const Locale('ar', 'SA')), DateTime.sunday);
      expect(defaultFirstWeekday(const Locale('en')), DateTime.sunday);
      expect(defaultFirstWeekday(const Locale('en', 'GB')), DateTime.sunday);
      expect(defaultFirstWeekday(const Locale('fr')), DateTime.sunday);
    });

    test('D-055 C19: the client\'s weekly-goal default is 4', () {
      expect(weeklyGoalDefaultDays, 4);
    });

    test('the daily time range comes from the days\' durations', () {
      ProgramDayView day(String id, int? seconds) => ProgramDayView(
        id: id,
        weekNumber: 1,
        dayNumber: 1,
        workoutReleaseId: 'w-$id',
        workout: ProgramDayWorkout(estimatedDurationSeconds: seconds),
      );
      ProgramReleaseView release(List<ProgramDayView> days) =>
          ProgramReleaseView(
            id: 'p',
            durationWeeks: 1,
            sessionsPerWeek: 3,
            difficulty: 'beginner',
            days: days,
          );
      expect(programDailyMinutes(release(const <ProgramDayView>[])), isNull);
      expect(
        programDailyMinutes(
          release(<ProgramDayView>[
            day('a', 540),
            day('b', 1561),
            day('c', null),
          ]),
        ),
        (9, 27),
      );
    });

    test('the support link is a mailto to the placeholder address', () {
      final uri = supportMailtoUri(subject: 'AZM: a workout I\'d like');
      expect(uri.scheme, 'mailto');
      expect(uri.path, supportEmailPlaceholder);
      expect(uri.toString(), contains('subject=AZM%3A%20a%20workout'));
    });
  });

  group('Home', () {
    for (final locale in <Locale>[AzmLocales.english, AzmLocales.arabic]) {
      testWidgets('PAR1-Q2, D-060 Q8: the carousel, body focus, then the '
          'suggestion; the Explore-more banner and the footer close Home '
          '(${locale.languageCode})', (tester) async {
        await pumpApp(tester, locale: locale);
        expect(
          top(tester, 'home-weekly-goal'),
          lessThan(top(tester, 'home-challenges')),
        );
        expect(
          top(tester, 'home-challenges'),
          lessThan(top(tester, 'home-levels')),
        );
        expect(
          top(tester, 'home-levels'),
          lessThan(top(tester, 'home-suggested-program')),
        );
        expect(
          top(tester, 'home-suggested-program'),
          lessThan(top(tester, 'home-explore-more')),
        );
        expect(
          top(tester, 'home-explore-more'),
          lessThan(top(tester, 'home-tell-us')),
        );
        final english = locale == AzmLocales.english;
        expect(
          find.text(english ? 'Challenge' : 'تحدي'),
          findsOneWidget,
          reason: 'p002/p129 section title',
        );
        expect(
          find.text(english ? 'HOME WORKOUTS' : 'التمارين المنزلية'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            english ? 'Home Workouts' : 'التمارين المنزلية',
          ),
          findsOneWidget,
          reason: 'screen readers hear the normal case',
        );

        await tester.tap(find.byKey(const Key('home-explore-more-go')));
        await tester.pumpAndSettle();
        expect(location(), AzmRoutes.exercisesPath);
      });
    }

    testWidgets('the error card stays above the carousel', (tester) async {
      await pumpApp(
        tester,
        enroll: true,
        arrange: (backend) => backend.failNextWithKind(
          MockOperation.fetchActiveEnrollment,
          AzmErrorKind.network,
        ),
      );
      expect(
        top(tester, 'home-error'),
        lessThan(top(tester, 'home-challenges')),
      );
      expect(find.byKey(const Key('home-state-cards')), findsNothing);
    });

    testWidgets('enrolled: today\'s card follows the carousel', (tester) async {
      await pumpApp(tester, enroll: true);
      expect(
        top(tester, 'home-challenges'),
        lessThan(top(tester, 'home-today-workout')),
      );
    });

    testWidgets('PAR1-Q6: "Tell us" opens a mail to the support address; '
        'with no mail app, the address in a snackbar', (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      final button = find.descendant(
        of: find.byKey(const Key('home-tell-us')),
        matching: find.byKey(const Key('tell-us-button')),
      );
      expect(find.text('لم تجد ما تبحث عنه؟'), findsOneWidget);
      expect(find.text('أخبرنا بما تريده'), findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(mailed, hasLength(1));
      expect(mailed.single.scheme, 'mailto');
      expect(mailed.single.path, supportEmailPlaceholder);
      expect(find.byKey(const Key('tell-us-unavailable')), findsNothing);

      mailOpens = false;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tell-us-unavailable')), findsOneWidget);
      expect(find.textContaining(supportEmailPlaceholder), findsOneWidget);
    });

    testWidgets(
      'the ordinary challenge card has no recommendation badge, days and '
      'title without the fact grid (DR4), the arrow on the pill, English '
      'capitals',
      (tester) async {
        await pumpApp(tester);
        const id = MockBackend.knownProgramReleaseId;
        final badge = find.byKey(const Key('program-suits-you-$id'));
        expect(badge, findsNothing);
        expect(find.text('SUITS YOU'), findsNothing);
        // DR4 (X9): only the personalised card carries the fact grid.
        expect(find.byKey(const Key('home-challenge-facts-$id')), findsNothing);
        expect(
          find.byKey(const Key('home-challenge-days-$id')),
          findsOneWidget,
        );
        final cta = find.byKey(const Key('home-challenge-cta-$id'));
        expect(
          find.descendant(of: cta, matching: find.text('START DAY 1')),
          findsOneWidget,
        );
        final arrow = find.descendant(
          of: cta,
          matching: find.byIcon(Icons.arrow_forward),
        );
        expect(arrow, findsOneWidget);
        expect(
          tester.getCenter(arrow).dx,
          greaterThan(
            tester
                .getCenter(
                  find.descendant(of: cta, matching: find.text('START DAY 1')),
                )
                .dx,
          ),
        );
      },
    );

    testWidgets('Arabic: no ordinary recommendation badge, the arrow '
        'after the label (mirrored)', (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic);
      const id = MockBackend.knownProgramReleaseId;
      expect(find.byKey(const Key('program-suits-you-$id')), findsNothing);
      final cta = find.byKey(const Key('home-challenge-cta-$id'));
      expect(
        tester
            .getCenter(
              find.descendant(
                of: cta,
                matching: find.byIcon(Icons.arrow_forward),
              ),
            )
            .dx,
        lessThan(
          tester
              .getCenter(
                find.descendant(of: cta, matching: find.text('ابدأ اليوم 1')),
              )
              .dx,
        ),
      );
    });

    for (final (locale, labels, fling) in <(Locale, List<String>, double)>[
      (
        AzmLocales.english,
        <String>['Abs', 'Arm', 'Chest', 'Legs', 'Back & shoulders'],
        -600,
      ),
      (
        AzmLocales.arabic,
        <String>['عضلات البطن', 'الذراع', 'الصدر', 'الساقين', 'الظهر والكتفين'],
        600,
      ),
    ]) {
      testWidgets('body focus: the reference\'s order and names, and a '
          'swipe pages to the next area (${locale.languageCode})', (
        tester,
      ) async {
        // Wide enough that the five tabs are all built.
        await pumpApp(
          tester,
          locale: locale,
          width: 900,
          overrides: <Override>[
            freeWorkoutListingsProvider.overrideWith((ref, _) async => _rows),
          ],
        );
        final tabs = <Finder>[
          for (final area in <String>[
            'abs',
            'arm',
            'chest',
            'leg',
            'shoulderBack',
          ])
            find.byKey(Key('home-area-$area-tab')),
        ];
        for (final (index, tab) in tabs.indexed) {
          expect(
            find.descendant(of: tab, matching: find.text(labels[index])),
            findsOneWidget,
            reason: labels[index],
          );
          if (index == 0) continue;
          final before = tester.getCenter(tabs[index - 1]).dx;
          final here = tester.getCenter(tab).dx;
          // Reading order: left to right in English, right to left in Arabic.
          expect(
            locale == AzmLocales.english ? here > before : here < before,
            isTrue,
            reason: labels[index],
          );
        }
        expect(
          find.byKey(const Key('home-level-workout-abs-beginner')),
          findsOneWidget,
        );
        await tester.fling(
          find.byKey(const Key('home-levels-pager')),
          Offset(fling, 0),
          1200,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('home-level-workout-arm-beginner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('home-level-workout-abs-beginner')),
          findsNothing,
        );
        expect(tester.getSemantics(tabs[1]), isSemantics(isSelected: true));
        // The other way goes back.
        await tester.fling(
          find.byKey(const Key('home-levels-pager')),
          Offset(-fling, 0),
          1200,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('home-level-workout-abs-beginner')),
          findsOneWidget,
        );
      });
    }
  });

  group('first-day wheel', () {
    testWidgets('p010: a scrolling wheel with one adjustable control; Save '
        'keeps the day it rests on', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('home-weekly-goal-edit')));
      await tester.pumpAndSettle();
      // No day stored: English's own first day, Sunday (PAR1-Q12).
      expect(find.text('Sunday'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-goal-first-day')));
      await tester.pumpAndSettle();
      expect(find.byType(ListWheelScrollView), findsOneWidget);
      final wheel = find.byKey(const Key('azm-wheel'));
      expect(
        tester.getSemantics(wheel),
        matchesSemantics(
          isSlider: true,
          value: 'Sunday',
          increasedValue: 'Monday',
          decreasedValue: 'Saturday',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      final node = tester.getSemantics(wheel);
      node.owner!.performAction(node.id, SemanticsAction.increase);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(wheel).value, 'Monday');
      await tester.tap(find.byKey(const Key('home-goal-first-day-save')));
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget);
    });
  });

  group('search', () {
    testWidgets('p012/p014: per-level chip hues, "min · exercises" rows and '
        'the Tell-us footer', (tester) async {
      await pumpApp(
        tester,
        overrides: <Override>[
          freeWorkoutListingsProvider.overrideWith((ref, _) async => _rows),
        ],
      );
      await tester.tap(find.byKey(const Key('home-search')));
      await tester.pumpAndSettle();
      Color hue(String level) => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(Key('search-level-$level')),
              matching: find.byType(Text),
            ),
          )
          .style!
          .color!;
      expect(hue('intermediate'), AzmTokens.levelIntermediate);
      expect(hue('advanced'), AzmTokens.levelAdvanced);
      expect(hue('beginner'), isNot(AzmTokens.levelIntermediate));
      expect(find.byKey(const Key('search-tell-us')), findsOneWidget);

      await tester.tap(find.byKey(const Key('search-level-beginner')));
      await tester.pumpAndSettle();
      expect(find.text('10 min · 8 exercises'), findsWidgets);
      expect(find.textContaining('Beginner ·'), findsNothing);
    });
  });
}
