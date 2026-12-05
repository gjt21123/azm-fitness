import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/features/progress/presentation/body_metric_sheets.dart';
import 'package:azm_app/features/progress/presentation/report_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR8 (PAR2 p108/p109/p114): the ruler's needle sits on the selected
/// tick, the spacing follows the width rule (D-060 Q2), the value under the
/// needle is not labelled, and the Report prints short weekday names.
void main() {
  Future<void> pumpRuler(
    WidgetTester tester, {
    required double width,
    required Locale locale,
    double value = 75,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        theme: AzmTheme.light(locale: locale),
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                MeasureRuler(
                  min: 20,
                  max: 300,
                  step: 0.1,
                  value: value,
                  onChanged: (_) {},
                  semanticLabel: (value) => value.toStringAsFixed(1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('the spacing is 8.5 dp at 425 and shrinks only below it', () {
    expect(MeasureRuler.spacingFor(425), 8.5);
    expect(MeasureRuler.spacingFor(480), 8.5);
    expect(MeasureRuler.spacingFor(360), closeTo(7.2, 0.001));
  });

  for (final locale in const <Locale>[Locale('ar'), Locale('en')]) {
    for (final width in const <double>[425, 360]) {
      testWidgets('the needle is on the value tick at $width dp '
          '(${locale.languageCode})', (tester) async {
        await pumpRuler(tester, width: width, locale: locale);
        final needle = tester.getCenter(
          find.byKey(const Key('measure-ruler-needle')),
        );
        final tick = tester.getCenter(
          find.byKey(const Key('measure-ruler-current')),
        );
        expect(tick.dx, closeTo(needle.dx, 0.01));
        expect(needle.dx, closeTo(width / 2, 0.01));
        // The ruler runs to the screen's edges through the 21 dp padding.
        final ruler = tester.getRect(find.byKey(const Key('measure-ruler')));
        expect(ruler.left, closeTo(0, 0.01));
        expect(ruler.right, closeTo(width, 0.01));
        // 75 is under the needle and not labelled; 74 and 76 are.
        final labels = tester
            .widgetList<Text>(find.byKey(const Key('measure-ruler-label')))
            .map((text) => text.data)
            .toSet();
        expect(labels, containsAll(<String>['74', '76']));
        expect(labels, isNot(contains('75')));
      });
    }
  }

  testWidgets('weekday names are short words in both languages', (
    tester,
  ) async {
    final sunday = DateTime(2026, 10, 18);
    final seen = <String, List<String>>{};
    for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          home: Builder(
            builder: (context) {
              seen[locale.languageCode] = <String>[
                for (var i = 0; i < 7; i++)
                  weekdayShort(context, sunday.add(Duration(days: i))),
              ];
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
    expect(seen['en'], <String>[
      'Sun',
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
    ]);
    expect(seen['ar']!.first, 'أحد');
    expect(seen['ar']!.last, 'سبت');
    expect(seen['ar']!.any((name) => name.startsWith('ال')), isFalse);
  });
}
