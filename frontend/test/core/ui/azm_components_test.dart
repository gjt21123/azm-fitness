import 'dart:io';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/ui/azm_bottom_sheet.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/core/ui/azm_card.dart';
import 'package:azm_app/core/ui/azm_list_row.dart';
import 'package:azm_app/core/ui/azm_pill.dart';
import 'package:azm_app/core/ui/azm_stat_tile.dart';
import 'package:azm_app/core/ui/azm_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DS2: the shared `core/ui/` components. Each one is at least 48 dp where
/// it is interactive, carries semantics, and passes the theme's contrast in
/// both brightnesses and both directions.
void main() {
  Widget host(
    Widget child, {
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
    double textScale = 1,
  }) {
    final theme = brightness == Brightness.light
        ? AzmTheme.light(locale: locale)
        : AzmTheme.dark(locale: locale);
    return MaterialApp(
      locale: locale,
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: AzmScriptTheme(child: child!),
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceMd),
          child: child,
        ),
      ),
    );
  }

  Widget gallery({VoidCallback? onTap}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      AzmPrimaryButton(label: 'Start workout', onPressed: onTap ?? () {}),
      const SizedBox(height: 8),
      AzmSecondaryButton(label: 'Leave program', onPressed: onTap ?? () {}),
      const SizedBox(height: 8),
      const AzmCard(child: Text('Weekly goal')),
      const SizedBox(height: 8),
      AzmListRow(
        icon: Icons.language,
        title: 'Language',
        value: 'English',
        onTap: onTap ?? () {},
      ),
      const Row(
        children: <Widget>[
          AzmPill(label: 'Suits you'),
          SizedBox(width: 8),
          AzmPill(label: 'Completed', tone: AzmPillTone.cream),
        ],
      ),
      const SizedBox(height: 8),
      const Row(
        children: <Widget>[
          Expanded(
            child: AzmStatTile(value: '5:00', label: 'Active time'),
          ),
        ],
      ),
    ],
  );

  for (final brightness in Brightness.values) {
    for (final locale in const <Locale>[Locale('ar'), Locale('en')]) {
      final label = '${brightness.name}, ${locale.languageCode}';

      testWidgets('every component meets text contrast ($label)', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          host(gallery(), brightness: brightness, locale: locale),
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  }

  group('buttons', () {
    testWidgets('a primary button is a labelled, tappable button of 48 dp', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(AzmPrimaryButton(label: 'Start', onPressed: () => taps++)),
      );

      final size = tester.getSize(find.byType(FilledButton));
      expect(size.height, greaterThanOrEqualTo(AzmTokens.minTapTarget));
      // Full width inside the 16 px host padding of an 800 px test view.
      expect(size.width, 800 - 2 * AzmTokens.spaceMd);
      expect(
        tester.getSemantics(find.byType(FilledButton)),
        matchesSemantics(
          label: 'Start',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.text('Start'));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('the prominent height is a floor that 200 % text can grow', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          AzmPrimaryButton(
            label: 'Enroll',
            minHeight: azmProminentButtonHeight,
            onPressed: () {},
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(FilledButton)).height,
        azmProminentButtonHeight,
      );

      await tester.pumpWidget(
        host(
          AzmPrimaryButton(
            label: 'Enroll in this program now',
            minHeight: azmProminentButtonHeight,
            onPressed: () {},
          ),
          textScale: 3,
        ),
      );
      final button = tester.getSize(find.byType(FilledButton));
      final text = tester.getSize(find.text('Enroll in this program now'));
      expect(button.height, greaterThanOrEqualTo(azmProminentButtonHeight));
      expect(button.height, greaterThanOrEqualTo(text.height));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a minHeight below the tap target is raised to 48 dp', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          AzmSecondaryButton(label: 'Back', minHeight: 30, onPressed: () {}),
        ),
      );
      expect(
        tester.getSize(find.byType(OutlinedButton)).height,
        AzmTokens.minTapTarget,
      );
    });

    testWidgets('a null callback disables the button', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const AzmSecondaryButton(label: 'Retry', onPressed: null)),
      );
      expect(
        tester.getSemantics(find.byType(OutlinedButton)),
        matchesSemantics(
          label: 'Retry',
          isButton: true,
          hasEnabledState: true,
          isFocusable: false,
        ),
      );
      handle.dispose();
    });
  });

  group('list row', () {
    testWidgets('a tappable row is a 48 dp button with its title and value', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        host(
          AzmListRow(
            icon: Icons.language,
            title: 'Language',
            value: 'English',
            onTap: () => taps++,
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(InkWell)).height,
        greaterThanOrEqualTo(AzmTokens.minTapTarget),
      );
      final node = tester.getSemantics(find.byType(AzmListRow));
      expect(node.label, contains('Language'));
      expect(node.label, contains('English'));
      expect(node.flagsCollection.isButton, isTrue);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.tap(find.text('Language'));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('a row with a trailing control is not announced as a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          AzmListRow(
            icon: Icons.volume_up,
            title: 'Sounds',
            trailing: Switch(value: true, onChanged: (_) {}),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Sounds')).flagsCollection.isButton,
        isFalse,
      );
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      handle.dispose();
    });

    testWidgets('the chevron and tile follow the reading direction', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          AzmListRow(icon: Icons.language, title: 'اللغة', onTap: () {}),
          locale: const Locale('ar'),
        ),
      );
      final tile = tester.getCenter(find.byIcon(Icons.language));
      final chevron = tester.getCenter(find.byIcon(Icons.chevron_right));
      expect(tile.dx, greaterThan(chevron.dx), reason: 'RTL: tile at start');
    });
  });

  group('card, pill and stat tile', () {
    testWidgets('the card follows the theme surfaces', (tester) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          host(const AzmCard(child: Text('x')), brightness: brightness),
        );
        // `MaterialApp` animates a theme change.
        await tester.pumpAndSettle();
        final box = tester.widget<Container>(
          find.descendant(
            of: find.byType(AzmCard),
            matching: find.byType(Container),
          ),
        );
        final decoration = box.decoration! as BoxDecoration;
        final surfaces = AzmSurfaces.forBrightness(brightness);
        expect(decoration.color, surfaces.card);
        expect((decoration.border! as Border).top.color, surfaces.cardEdge);
      }
    });

    testWidgets('a stat tile reads its figure and label as one item', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const AzmStatTile(value: '1', label: 'Completed')),
      );
      // One node whose label holds both texts, not two separate nodes.
      expect(find.bySemanticsLabel(RegExp(r'^1\s+Completed$')), findsOneWidget);
      expect(find.bySemanticsLabel('Completed'), findsNothing);
      handle.dispose();
    });

    testWidgets('a pill is its own semantics node with its label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(const AzmPill(label: 'Suits you')));
      expect(
        tester.getSemantics(find.byType(AzmPill)),
        matchesSemantics(label: 'Suits you'),
      );
      handle.dispose();
    });
  });

  group('bottom sheet', () {
    for (final onInk in <bool>[false, true]) {
      testWidgets('opens with a header title (onInk: $onInk)', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          host(
            Builder(
              builder: (context) => AzmPrimaryButton(
                label: 'Open',
                onPressed: () => showAzmBottomSheet<void>(
                  context: context,
                  onInk: onInk,
                  builder: (context) => AzmBottomSheetScaffold(
                    onInk: onInk,
                    bodyKey: const Key('sheet-body'),
                    title: 'Privacy policy',
                    children: const <Widget>[Text('Summary')],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('sheet-body')), findsOneWidget);
        expect(
          tester
              .getSemantics(find.text('Privacy policy'))
              .flagsCollection
              .isHeader,
          isTrue,
        );
        final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
        // RP1 (D-043): the reference's sheets have no drag handle (d044).
        expect(sheet.showDragHandle, isFalse);
        if (onInk) expect(sheet.backgroundColor, AzmTokens.ink);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  });

  test('withoutColor keeps the role metrics and drops the colour', () {
    final role = AzmTheme.light().textTheme.titleMedium!;
    final bare = role.withoutColor;
    expect(bare.color, isNull);
    expect(bare.fontSize, role.fontSize);
    expect(bare.fontWeight, role.fontWeight);
    expect(bare.fontFamily, role.fontFamily);
    expect(bare.height, role.height);
    expect(bare.letterSpacing, role.letterSpacing);
  });

  // The DS2 sweep moved every per-screen `TextStyle(fontSize: …)` onto the
  // theme roles; this keeps new ones from creeping back into the shared
  // components or the feature screens.
  test('no hand-sized TextStyle in core/ui or any feature screen', () {
    final offenders = <String>[];
    final roots = <Directory>[
      Directory('lib/core/ui'),
      ...Directory('lib/features')
          .listSync()
          .whereType<Directory>()
          .map((feature) => Directory('${feature.path}/presentation'))
          .where((dir) => dir.existsSync()),
    ];
    final pattern = RegExp(r'TextStyle\(\s*(?:[^()]*,\s*)?fontSize:');
    for (final root in roots) {
      for (final file in root.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        // `withoutColor` copies a role's own size; it sets no size of its
        // own.
        if (file.path.endsWith('azm_text.dart')) continue;
        if (pattern.hasMatch(file.readAsStringSync())) offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
