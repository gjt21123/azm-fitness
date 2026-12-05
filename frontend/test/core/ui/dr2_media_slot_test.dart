import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR2 (D-060 Q1, D-061, RFC-0011 §C.5): the one light media slot and its
/// resolver seam.
void main() {
  const figure = AzmMediaFigure.asset(
    'assets/exercise_media/placeholder_push_up.svg',
  );
  const key = AzmMediaKey.workout('w-1', role: AzmMediaRole.hero);

  Widget host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
      MaterialApp(
        home: Directionality(
          textDirection: direction,
          child: Center(child: SizedBox(width: 120, height: 90, child: child)),
        ),
      );

  ColoredBox? well(WidgetTester tester) {
    final boxes = tester
        .widgetList<ColoredBox>(
          find.descendant(
            of: find.byType(AzmMediaSlot),
            matching: find.byType(ColoredBox),
          ),
        )
        .toList();
    return boxes.isEmpty ? null : boxes.first;
  }

  testWidgets('light: the #FAFAFA well and the figure, no frame', (
    tester,
  ) async {
    await tester.pumpWidget(host(const AzmMediaSlot(figure: figure)));
    expect(well(tester)?.color, AzmTokens.mediaWell);
    expect(AzmTokens.mediaWell, const Color(0xFFFAFAFA));
    final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(svg.bytesLoader, isA<FramelessSvgAssetLoader>());
  });

  testWidgets('layer: no well', (tester) async {
    await tester.pumpWidget(
      host(const AzmMediaSlot(figure: figure, tone: AzmMediaTone.layer)),
    );
    expect(well(tester), isNull);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('decorative unless labelled', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const AzmMediaSlot(figure: figure)));
    expect(find.bySemanticsLabel('Push-up'), findsNothing);
    await tester.pumpWidget(
      host(const AzmMediaSlot(figure: figure, semanticLabel: 'Push-up')),
    );
    expect(find.bySemanticsLabel('Push-up'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('no scope or a null answer: the placeholder', (tester) async {
    await tester.pumpWidget(
      host(
        AzmMediaResolverScope(
          resolver: (_, _, _) => null,
          child: const AzmMediaSlot(mediaKey: key, figure: figure),
        ),
      ),
    );
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('a resolved picture replaces the figure; the key and size '
      'reach the resolver; the scrim covers only the picture', (tester) async {
    AzmMediaKey? asked;
    Size? size;
    final scrim = LinearGradient(
      colors: <Color>[Colors.black54, Colors.black54],
    );
    Widget slot({Gradient? withScrim}) => AzmMediaResolverScope(
      resolver: (_, k, s) {
        asked = k;
        size = s;
        return const ColoredBox(key: Key('photo'), color: Colors.red);
      },
      child: AzmMediaSlot(mediaKey: key, figure: figure, scrim: withScrim),
    );
    await tester.pumpWidget(host(slot()));
    expect(asked, key);
    expect(size, const Size(120, 90));
    expect(find.byKey(const Key('photo')), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AzmMediaSlot),
        matching: find.byType(IgnorePointer),
      ),
      findsNothing,
    );

    await tester.pumpWidget(host(slot(withScrim: scrim)));
    final decorated = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(AzmMediaSlot),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      decorated.any(
        (box) => (box.decoration as BoxDecoration?)?.gradient == scrim,
      ),
      isTrue,
    );
  });

  testWidgets('a caller-resolved child wins over the resolver', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      host(
        AzmMediaResolverScope(
          resolver: (_, _, _) {
            calls++;
            return null;
          },
          child: const AzmMediaSlot(
            mediaKey: key,
            figure: figure,
            child: SizedBox(key: Key('own')),
          ),
        ),
      ),
    );
    expect(calls, 0);
    expect(find.byKey(const Key('own')), findsOneWidget);
  });

  testWidgets('RTL moves the figure, never mirrors it', (tester) async {
    await tester.pumpWidget(
      host(
        const AzmMediaSlot(
          figure: figure,
          figureFraction: 0.5,
          alignment: AlignmentDirectional.centerEnd,
        ),
        direction: TextDirection.rtl,
      ),
    );
    final slot = tester.getRect(find.byType(AzmMediaSlot));
    final picture = tester.getRect(find.byType(SvgPicture));
    expect(picture.left, closeTo(slot.left, 0.5));
    expect(
      find.descendant(
        of: find.byType(AzmMediaSlot),
        matching: find.byType(Transform),
      ),
      findsNothing,
    );
  });

  test('the frame is stripped from the development figures', () {
    const svg =
        '<svg><rect x="4" y="4" width="112" height="112" rx="18" '
        'fill="none" stroke="currentColor"/><circle cx="60" cy="34" r="9"/>'
        '</svg>';
    expect(
      FramelessSvgAssetLoader.strip(svg),
      '<svg><circle cx="60" cy="34" r="9"/></svg>',
    );
  });

  test('keys compare by value', () {
    expect(
      const AzmMediaKey.program('p', role: AzmMediaRole.hero),
      const AzmMediaKey(AzmMediaSubject.program, 'p', AzmMediaRole.hero),
    );
    expect(
      const AzmMediaKey.program('p'),
      isNot(const AzmMediaKey.program('p', role: AzmMediaRole.hero)),
    );
    expect(
      const FramelessSvgAssetLoader('a.svg'),
      const FramelessSvgAssetLoader('a.svg'),
    );
  });
}
