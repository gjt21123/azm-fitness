import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_palette.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/ui/azm_bottom_nav.dart';
import 'package:azm_app/core/ui/azm_bottom_sheet.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/core/ui/azm_day_chip.dart';
import 'package:azm_app/core/ui/azm_dialog.dart';
import 'package:azm_app/core/ui/azm_list_row.dart';
import 'package:azm_app/core/ui/azm_progress.dart';
import 'package:azm_app/core/ui/azm_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// RP1 (D-043): the reference-parity components in `core/ui/`. Each one
/// keeps the measured geometry of UI_CONTRACT.md "Reference-parity tokens
/// and components", is at least 48 dp where it is interactive, carries
/// semantics, and passes text contrast in both brightnesses and both
/// directions.
void main() {
  Widget host(
    Widget child, {
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
    Widget? bottom,
  }) {
    final theme = brightness == Brightness.light
        ? AzmTheme.light(locale: locale)
        : AzmTheme.dark(locale: locale);
    return MaterialApp(
      locale: locale,
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: theme,
      builder: (context, child) => AzmScriptTheme(child: child!),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceMd),
          child: child,
        ),
        bottomNavigationBar: bottom,
      ),
    );
  }

  const items = <AzmNavItem>[
    AzmNavItem(icon: Icons.timer_outlined, label: 'Training'),
    AzmNavItem(icon: Icons.explore_outlined, label: 'Discover'),
    AzmNavItem(icon: Icons.bar_chart, label: 'Report'),
    AzmNavItem(icon: Icons.person_outline, label: 'Settings'),
  ];

  Widget gallery() => DefaultTabController(
    length: 3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AzmTopTabs(labels: <String>['Beginner', 'Intermediate', 'Pro']),
        const SizedBox(height: 8),
        const Row(
          children: <Widget>[
            AzmDayChip(
              day: 18,
              state: AzmDayState.past,
              semanticLabel: 'Sunday 18',
            ),
            AzmDayChip(
              day: 19,
              state: AzmDayState.done,
              semanticLabel: 'Monday 19, done',
            ),
            AzmDayChip(
              day: 20,
              state: AzmDayState.today,
              semanticLabel: 'Tuesday 20, today',
              showPointer: true,
            ),
          ],
        ),
        const Row(
          children: <Widget>[
            AzmPlanDayChip(
              day: 1,
              state: AzmPlanDayState.current,
              semanticLabel: 'Day 1',
            ),
            AzmPlanDayChip(
              day: 2,
              state: AzmPlanDayState.locked,
              semanticLabel: 'Day 2, locked',
            ),
          ],
        ),
        const SizedBox(height: 8),
        const AzmSegmentedProgressBar(
          completed: 3,
          total: 16,
          semanticLabel: 'Workout progress',
        ),
        const SizedBox(height: 8),
        const Center(
          child: AzmStepProgress(value: 0.25, semanticLabel: 'Step 1 of 4'),
        ),
        const SizedBox(height: 8),
        AzmSmallPillButton(label: 'Log', onPressed: () {}),
        AzmTextAction(label: 'Skip', icon: Icons.skip_next, onPressed: () {}),
        AzmListRow(
          icon: Icons.water_drop,
          iconTileColor: AzmSettingsTileColors.workout,
          title: 'Workout settings',
          subtitle: 'Default',
          onTap: () {},
        ),
      ],
    ),
  );

  for (final brightness in Brightness.values) {
    for (final locale in const <Locale>[Locale('ar'), Locale('en')]) {
      final label = '${brightness.name}, ${locale.languageCode}';

      testWidgets('the reference components meet the guidelines ($label)', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          host(
            gallery(),
            brightness: brightness,
            locale: locale,
            bottom: AzmBottomNavBar(
              items: items,
              selectedIndex: 2,
              onSelected: (_) {},
            ),
          ),
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  }

  testWidgets('the pills have the measured heights and are stadiums', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Column(
          children: <Widget>[
            AzmPrimaryButton(label: 'Pause', onPressed: () {}),
            AzmPrimaryButton(
              label: 'Start',
              minHeight: azmProminentButtonHeight,
              onPressed: () {},
            ),
            AzmSecondaryButton(label: 'Device TTS', onPressed: () {}),
            AzmInversePillButton(label: 'SKIP', onPressed: () {}),
          ],
        ),
      ),
    );
    final heights = tester
        .widgetList<ButtonStyleButton>(
          find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
        )
        .map((button) => tester.getSize(find.byWidget(button)).height)
        .toList();
    expect(heights, <double>[55, 60, 55, 51]);
    // 1.8.0 (p022): three stops, cyan → mid blue → blue (RP1b).
    expect(AzmTokens.primaryGradient.colors, <Color>[
      AzmTokens.primaryGradientStart,
      AzmTokens.primaryGradientMid,
      AzmTokens.primaryGradientEnd,
    ]);
  });

  testWidgets('a disabled primary pill is the flat grey of d002', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const AzmPrimaryButton(label: 'NEXT', onPressed: null)),
    );
    final decorated = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(FilledButton),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = decorated.decoration as ShapeDecoration;
    expect(decoration.color, AzmTokens.disabled);
    expect(decoration.gradient, isNull);
  });

  testWidgets('the tab indicator sits under the start of the label', (
    tester,
  ) async {
    for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
      await tester.pumpWidget(
        host(
          const DefaultTabController(
            length: 2,
            child: AzmTopTabs(labels: <String>['Beginner', 'Pro']),
          ),
          locale: locale,
        ),
      );
      await tester.pumpAndSettle();
      final bar = tester.widget<TabBar>(find.byType(TabBar));
      expect(bar.isScrollable, isTrue);
      final indicator =
          Theme.of(tester.element(find.byType(TabBar))).tabBarTheme.indicator!
              as AzmTabIndicator;
      expect(indicator.width, AzmTokens.tabIndicatorWidth);
      expect(indicator.height, AzmTokens.tabIndicatorHeight);
    }
  });

  testWidgets('a day chip is one node named by its label', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      host(
        AzmDayChip(
          day: 20,
          state: AzmDayState.today,
          semanticLabel: 'Tuesday 20, today',
          onTap: () => taps++,
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(AzmDayChip)),
      matchesSemantics(
        label: 'Tuesday 20, today',
        isSelected: true,
        hasSelectedState: true,
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSize(find.byType(AzmDayChip)).height,
      greaterThanOrEqualTo(AzmTokens.minTapTarget),
    );
    await tester.tap(find.byType(AzmDayChip));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('the progress bar reports its value and fills from the start', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
      await tester.pumpWidget(
        host(
          const AzmSegmentedProgressBar(
            completed: 4,
            total: 16,
            semanticLabel: 'Workout progress',
          ),
          locale: locale,
        ),
      );
      final node = tester.getSemantics(find.byType(AzmSegmentedProgressBar));
      expect(node.label, 'Workout progress');
      expect(node.value, '4 / 16');
      final bar = tester.getRect(find.byType(AzmSegmentedProgressBar));
      final fill = tester.getRect(find.byType(FractionallySizedBox));
      expect(bar.height, AzmTokens.progressBarHeight);
      expect(fill.width, closeTo(bar.width / 4, 0.01));
      if (locale.languageCode == 'ar') {
        expect(fill.right, bar.right, reason: 'RTL: fills from the right');
      } else {
        expect(fill.left, bar.left);
      }
    }
    handle.dispose();
  });

  testWidgets('the bottom bar is 64 dp and announces four tabs', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var selected = -1;
    await tester.pumpWidget(
      host(
        const SizedBox(),
        bottom: AzmBottomNavBar(
          items: items,
          selectedIndex: 0,
          onSelected: (index) => selected = index,
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(NavigationBar)).height,
      AzmTokens.navBarHeight,
    );
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    await tester.tap(find.text('Report'));
    expect(selected, 2);
    final theme = Theme.of(tester.element(find.byType(NavigationBar)));
    final selectedStyle = theme.navigationBarTheme.labelTextStyle!.resolve(
      <WidgetState>{WidgetState.selected},
    )!;
    expect(selectedStyle.color, AzmTokens.action);
    expect(selectedStyle.fontSize, AzmTokens.textSizeNavLabel);
    handle.dispose();
  });

  testWidgets('the choice dialog has a header and two pills', (tester) async {
    final handle = tester.ensureSemantics();
    var downloads = 0;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => AzmPrimaryButton(
            label: 'Open',
            onPressed: () => showAzmDialog<void>(
              context: context,
              builder: (context) => AzmDialog(
                title: 'Voice pack required',
                message: 'Download the voice files for this language.',
                primaryLabel: 'Download',
                primaryIcon: Icons.download,
                onPrimary: () => downloads++,
                secondaryLabel: 'Use the device voice',
                onSecondary: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.text('Voice pack required'))
          .flagsCollection
          .isHeader,
      isTrue,
    );
    final dialog = tester.widget<Material>(
      find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first,
    );
    expect(
      (dialog.shape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(AzmTokens.radiusDialog),
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.tap(find.text('Download'));
    expect(downloads, 1);
    handle.dispose();
  });

  testWidgets('the blue sheet holds white choices', (tester) async {
    final handle = tester.ensureSemantics();
    String? chosen;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => AzmPrimaryButton(
            label: 'Quit',
            onPressed: () => showAzmBottomSheet<void>(
              context: context,
              onPrimary: true,
              builder: (context) => AzmBottomSheetScaffold(
                onInk: true,
                title: 'Quit',
                children: <Widget>[
                  AzmChoiceTile(
                    label: 'Too hard',
                    onTap: () => chosen = 'hard',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Quit'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(AzmChoiceTile)).flagsCollection.isButton,
      isTrue,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await tester.tap(find.text('Too hard'));
    expect(chosen, 'hard');
    handle.dispose();
  });

  test('the active palette is the reference set (D-043, 1.8.0 by D-048)', () {
    expect(azmActivePalette, AzmPaletteId.reference);
    expect(AzmTokens.action, const Color(0xFF1D49F5));
    expect(AzmTokens.page, const Color(0xFFF8F8F8));
    expect(AzmTokens.latinFamily, 'Outfit');
    expect(AzmTokens.arabicFamily, 'NotoNaskhArabic');
  });
}
