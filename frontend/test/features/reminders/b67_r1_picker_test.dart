import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/golden_harness.dart';
import '../../support/reminder_app_harness.dart';
import '../../support/reminder_test_support.dart';
import '../../support/semantics_actions.dart';
import 'support/b67_revised_picker.dart';

// Current production control and explicitly isolated prototype. No activation
// define/provider changes production routing; no golden baseline is updated.
const _output = String.fromEnvironment('B67_R1_OUTPUT');
const _frame = Key('b67-frame');
const _id = 'b67-existing';
Finder _part(String name) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
Finder get _native =>
    find.descendant(of: _part('_Dial'), matching: find.byType(CustomPaint));
dynamic _paint(WidgetTester t) => t.widget<CustomPaint>(_native).painter;
Finder _key(String key) => find.byKey(Key('b67r1-$key'));
B67RevisedDial _live(WidgetTester t) =>
    t.widget<B67RevisedDial>(find.byType(B67RevisedDial));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 350));
  await t.pumpAndSettle();
}

Future<void> _open(WidgetTester t) =>
    _tap(t, find.byKey(const Key('reminder-time-b67-existing')));
Future<void> _action(WidgetTester t, bool confirm) async {
  final l = MaterialLocalizations.of(t.element(find.byType(Dialog)));
  final f = find.widgetWithText(
    TextButton,
    confirm ? l.okButtonLabel : l.cancelButtonLabel,
  );
  expect(t.getSize(f).width, greaterThanOrEqualTo(48));
  expect(t.getSize(f).height, greaterThanOrEqualTo(48));
  await _tap(t, f);
}

Future<ReminderAppHarness> _route(
  WidgetTester t, {
  required bool narrow,
  required bool dark,
  bool device24 = false,
}) async {
  t.view
    ..physicalSize = narrow ? const Size(1080, 2340) : const Size(1264, 2736)
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  // Retained native control; shipping B67 defaults are tested separately.
  final h = ReminderAppHarness(
    nativeDialControl: true,
    locale: const Locale('ar'),
    store: InMemoryReminderStore(
      storedReminders(<Reminder>[
        Reminder(id: _id, minuteOfDay: 21 * 60, weekdays: <int>[3, 5]),
      ]),
    ),
  );
  addTearDown(h.dispose);
  if (dark) {
    await h.container
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
  }
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await t.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(t.view).copyWith(
        textScaler: TextScaler.linear(1),
        alwaysUse24HourFormat: device24,
      ),
      child: UncontrolledProviderScope(
        container: h.container,
        child: const RepaintBoundary(key: _frame, child: AzmApp()),
      ),
    ),
  );
  await t.pumpAndSettle();
  h.container.read(routerProvider).go(AzmRoutes.profilePath);
  await t.pumpAndSettle();
  await _tap(t, find.byKey(const Key('settings-general')));
  await _tap(t, find.byKey(const Key('settings-reminders')));
  await _open(t);
  expect(find.byType(TimePickerDialog), findsOneWidget);
  final c = t.element(_native);
  expect(Localizations.localeOf(c), const Locale('ar'));
  expect(Directionality.of(c), TextDirection.rtl);
  expect(MediaQuery.alwaysUse24HourFormatOf(c), isTrue);
  expect(MediaQuery.textScalerOf(c).scale(17), 17);
  expect(
    MediaQuery.sizeOf(c).width,
    closeTo(narrow ? 360 : 1264 / 2.975, .001),
  );
  expect(MediaQuery.devicePixelRatioOf(c), narrow ? 3 : 2.975);
  expect(Theme.of(c).brightness, dark ? Brightness.dark : Brightness.light);
  expect(t.view.viewPadding.top, 138);
  expect(t.view.viewPadding.bottom, 66);
  expect(MediaQuery.viewPaddingOf(c), EdgeInsets.zero);
  return h;
}

void _stored(ReminderAppHarness h, int value, int writes) {
  final rows = decodeReminderDocument(h.store.raw).document.reminders;
  expect(rows, hasLength(1));
  expect(rows.single.id, _id);
  expect(rows.single.minuteOfDay, value);
  expect(rows.single.weekdays.toSet(), <int>{3, 5});
  expect(rows.single.enabled, isTrue);
  expect(h.store.writeCount, writes);
  expect(h.scheduler.requestCount, 0);
  expect(h.scheduler.openSettingsCount, 0);
}

// Independently calculate physical points for native standard100% geometry;
// never use the prototype's mapping to validate the production control.
Offset _nativePoint(WidgetTester t, int hour) {
  final rect = t.getRect(_native);
  final radius = rect.shortestSide / 2 - 28 - (hour >= 12 ? 28 : 0);
  final angle = hour % 12 * math.pi / 6 - math.pi / 2;
  return rect.center + Offset(math.cos(angle), math.sin(angle)) * radius;
}

Future<void> _nativeHour(WidgetTester t, int hour) async {
  await _tap(t, _part('_DialHourControl'));
  await t.tapAt(_nativePoint(t, hour));
  await t.pumpAndSettle();
  await _tap(t, _part('_DialHourControl'));
  expect(_paint(t).selectedValue, hour);
  final l = MaterialLocalizations.of(t.element(_native));
  expect(
    find.descendant(
      of: _part('_DialHourControl'),
      matching: find.text(
        l.formatHour(
          TimeOfDay(hour: hour, minute: 0),
          alwaysUse24HourFormat: true,
        ),
      ),
    ),
    findsOneWidget,
  );
}

List<double> _rect(Rect r, double d) => [
  r.left * d,
  r.top * d,
  r.right * d,
  r.bottom * d,
];
Future<void> _captureNative(WidgetTester t, String name) async {
  final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
  final data = <String, Object?>{
    'name': name,
    'surfacePx': _rect(
      t.getRect(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first,
      ),
      t.view.devicePixelRatio,
    ),
    'fields': [
      for (var i = 0; i < fields.length; i++)
        {
          'rectPx': _rect(
            t.getRect(find.byType(TextField).at(i)),
            t.view.devicePixelRatio,
          ),
          'style': fields[i].style.toString(),
          'value': fields[i].controller?.text,
          'scaler': MediaQuery.textScalerOf(
            t.element(find.byType(TextField).at(i)),
          ).scale(44),
        },
    ],
    'text': [
      for (final f
          in find
              .descendant(of: find.byType(Dialog), matching: find.byType(Text))
              .evaluate())
        {
          'text': (f.widget as Text).data,
          'style': (f.widget as Text).style.toString(),
          'rectPx': _rect(
            t.getRect(find.byWidget(f.widget)),
            t.view.devicePixelRatio,
          ),
        },
    ],
  };
  final c = t.element(find.byType(Dialog));
  data['locale'] = Localizations.localeOf(c).toLanguageTag();
  data['direction'] = Directionality.of(c).name;
  data['dpr'] = t.view.devicePixelRatio;
  data['scale17'] = MediaQuery.textScalerOf(c).scale(17);
  data['physicalSize'] = [
    t.view.physicalSize.width,
    t.view.physicalSize.height,
  ];
  data['insets'] = [t.view.viewPadding.top, t.view.viewPadding.bottom];
  final native = _native.evaluate().isNotEmpty,
      revised = _key('dial').evaluate().isNotEmpty;
  if (native || revised) {
    final dial = native ? _native : _key('dial');
    data['dialPx'] = _rect(t.getRect(dial), t.view.devicePixelRatio);
    for (final hour in [true, false]) {
      final f = native
          ? _part(hour ? '_DialHourControl' : '_DialMinuteControl')
          : _key(hour ? 'hour-control' : 'minute-control');
      data[hour ? 'hourControlPx' : 'minuteControlPx'] = _rect(
        t.getRect(f),
        t.view.devicePixelRatio,
      );
    }
    if (native) {
      data['nativeDiskRadiusDp'] = _paint(t).dotRadius;
    }
    if (revised) {
      data['labels'] = [
        for (var v = 0; v < 24; v++)
          {
            'value': v,
            'text': t
                .widget<Text>(
                  find.descendant(
                    of: _key('label-$v'),
                    matching: find.byType(Text),
                  ),
                )
                .data,
            'textRectPx': _rect(
              t.getRect(
                find.descendant(
                  of: _key('label-$v'),
                  matching: find.byType(Text),
                ),
              ),
              t.view.devicePixelRatio,
            ),
          },
      ];
    }
  }
  debugPrint('B67_R1_NATIVE ${jsonEncode(data)}');
  if (_output.isEmpty) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  await t.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: t.view.devicePixelRatio);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final root = Directory(_output);
    await root.create(recursive: true);
    await File('${root.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    await File('${root.path}/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  });
}

Future<Map<int, Set<int>>> _masks(WidgetTester t) async {
  final d = t.view.devicePixelRatio,
      w = t.view.physicalSize.width.round(),
      result = <int, Set<int>>{};
  for (var v = 0; v < 24; v++) {
    final f = find.descendant(
          of: _key('label-$v'),
          matching: find.byType(Text),
        ),
        text = t.widget<Text>(
          find.descendant(of: _key('label-$v'), matching: find.byType(Text)),
        );
    final pos = t.getTopLeft(f),
        p = TextPainter(
          text: TextSpan(text: text.data, style: text.style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(t.element(f)),
        )..layout();
    final x = (pos.dx * d).floor() - 2,
        y = (pos.dy * d).floor() - 2,
        rec = ui.PictureRecorder();
    p.paint(
      Canvas(rec)
        ..scale(d)
        ..translate(-x / d, -y / d),
      pos,
    );
    final pic = rec.endRecording(),
        img = await pic.toImage(
          (p.width * d).ceil() + 6,
          (p.height * d).ceil() + 6,
        ),
        rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final mask = <int>{};
    for (var py = 0; py < img.height; py++) {
      for (var px = 0; px < img.width; px++) {
        if (rgba!.getUint8((py * img.width + px) * 4 + 3) > 16) {
          mask.add((y + py) * w + x + px);
        }
      }
    }
    result[v] = mask;
    p.dispose();
    pic.dispose();
    img.dispose();
  }
  return result;
}

Future<Map<String, Object?>> _selectionInk(
  WidgetTester t,
  Map<int, Set<int>> masks,
) async {
  final hour = _live(t).time.hour,
      d = t.view.devicePixelRatio,
      w = t.view.physicalSize.width.round(),
      r = t.getRect(_key('dial'));
  final point = t.getCenter(_key('label-$hour')) * d;
  double dist(int pixel) =>
      (Offset(pixel % w + .5, pixel ~/ w + .5) - point).distance;
  final selectedOutside = masks[hour]!.where((p) => dist(p) > 16 * d).length;
  var nativeSizedNeighbor = 0;
  var nearest = double.infinity;
  for (final e in masks.entries) {
    if (e.key == hour) continue;
    for (final p in e.value) {
      final v = dist(p);
      if (v < 24 * d) nativeSizedNeighbor++;
      nearest = math.min(nearest, v - 16 * d);
    }
  }
  final paint =
      t
              .widget<CustomPaint>(
                find.descendant(
                  of: _key('dial'),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as B67FilledSelection;
  final origin = Offset(
    (r.left * d).floorToDouble(),
    (r.top * d).floorToDouble(),
  );
  final rec = ui.PictureRecorder(),
      canvas = Canvas(rec)
        ..scale(d)
        ..translate(r.left - origin.dx / d, r.top - origin.dy / d);
  B67FilledSelection(
    geometry: paint.geometry,
    value: paint.value,
    hours: paint.hours,
    face: Colors.transparent,
    accent: paint.accent,
    avoid: paint.avoid,
  ).paint(canvas, r.size);
  final pic = rec.endRecording(),
      img = await pic.toImage(
        (r.width * d).ceil() + 2,
        (r.height * d).ceil() + 2,
      ),
      rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final decoration = <int>{};
  for (var y = 0; y < img.height; y++) {
    for (var x = 0; x < img.width; x++) {
      if (rgba!.getUint8((y * img.width + x) * 4 + 3) > 16) {
        decoration.add((origin.dy.toInt() + y) * w + origin.dx.toInt() + x);
      }
    }
  }
  var overlaps = 0;
  for (final e in masks.entries) {
    if (e.key != hour) overlaps += decoration.intersection(e.value).length;
  }
  pic.dispose();
  img.dispose();
  expect(selectedOutside, 0, reason: 'selected$hour ink outside16dp disk');
  expect(overlaps, 0, reason: 'selected$hour disk/hand alters neighbor ink');
  expect(nearest, greaterThan(0));
  return {
    'hour': hour,
    'selectedInkOutsideDisk': selectedOutside,
    'neighborDecorationOverlap': overlaps,
    'minimumNeighborDiskGapPx': nearest,
    'selectedInkMarginPx': 16 * d - masks[hour]!.map(dist).reduce(math.max),
    'counterfactual24dpNeighborPixels': nativeSizedNeighbor,
  };
}

Future<void> _writeMetrics(
  WidgetTester t,
  String cell,
  Map<String, Object?> metrics,
) async {
  debugPrint('B67_R1_METRICS ${jsonEncode(metrics)}');
  if (_output.isEmpty) return;
  await t.runAsync(
    () =>
        File('$_output/r1_${cell}_metrics.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(metrics)),
  );
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final narrow in [false, true]) {
    for (final dark in [false, true]) {
      final cell =
          '${narrow ? 'narrow' : 'capture'}_${dark ? 'dark' : 'light'}';
      testWidgets('B67 R1 native full dialog/input $cell', (t) async {
        final h = await _route(t, narrow: narrow, dark: dark);
        final writes = h.store.writeCount;
        await _captureNative(t, 'native_${cell}_dial');
        for (final hour in [0, 12, 8, 22]) {
          await _nativeHour(t, hour);
          await _captureNative(t, 'native_${cell}_$hour');
        }
        await _nativeHour(t, 21);
        await _tap(t, find.byIcon(Icons.keyboard_outlined));
        await _captureNative(t, 'native_${cell}_input');
        await _tap(t, find.byType(TextField).first);
        await _captureNative(t, 'native_${cell}_focused_input');
        await t.enterText(find.byType(TextField).at(0), '24');
        await _action(t, true);
        await _captureNative(t, 'native_${cell}_invalid_input');

        await t.enterText(find.byType(TextField).at(0), '21');
        await t.enterText(find.byType(TextField).at(1), '37');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        expect(find.byType(TimePickerDialog), findsOneWidget);
        await _tap(t, find.byIcon(Icons.access_time));
        expect(_paint(t).selectedValue, 21);
        await _action(t, false);
        _stored(h, 1260, writes);
      });
      testWidgets('B67 R1 filled selections/header/input $cell', (t) async {
        final semantics = t.ensureSemantics();
        try {
          final h = await _route(t, narrow: narrow, dark: dark),
              writes = h.store.writeCount;
          await _action(t, false);
          final c = t.element(
            find.byKey(const Key('reminder-time-b67-existing')),
          );
          Future<TimeOfDay?> launch() =>
              showB67Revised(c, const TimeOfDay(hour: 21, minute: 0));
          var result = launch();
          await t.pumpAndSettle();
          await _captureNative(t, 'r1_${cell}_dial');
          final center = t.getRect(_key('dial')).center;
          final scheme = Theme.of(c).colorScheme,
              face = dark
                  ? Theme.of(c).colorScheme.surfaceContainerHighest
                  : const Color(0xffeeeeee);
          final selectedContrast = _contrast(scheme.onPrimary, scheme.primary),
              neutralContrast = _contrast(scheme.onSurface, face);
          expect(selectedContrast, greaterThanOrEqualTo(4.5));
          expect(neutralContrast, greaterThanOrEqualTo(4.5));
          expect(
            t.getCenter(_key('label-12')).dy,
            lessThan(t.getCenter(_key('label-0')).dy),
          );
          final masks = await t.runAsync(() => _masks(t));
          for (var a = 0; a < 24; a++) {
            for (var b = a + 1; b < 24; b++) {
              expect(masks![a]!.intersection(masks[b]!), isEmpty);
            }
          }
          final rows = <Map<String, Object?>>[];
          for (var hour = 0; hour < 24; hour++) {
            await _tap(t, _key('hour-control'));
            final angle = hour % 12 * math.pi / 6 - math.pi / 2,
                radius = (hour == 0 || hour >= 13) ? 72.0 : 100.0;
            final point =
                center + Offset(math.cos(angle), math.sin(angle)) * radius;
            expect(
              (t.getCenter(_key('label-$hour')) - point).distance,
              lessThan(.001),
            );
            await t.tapAt(point);
            await t.pumpAndSettle();
            expect(_live(t).time.hour, hour);
            await _tap(t, _key('hour-control'));
            final node = t.getSemantics(_key('label-$hour')).getSemanticsData(),
                l = MaterialLocalizations.of(c);
            expect(
              node.value,
              hour == 0
                  ? l.formatHour(
                      const TimeOfDay(hour: 0, minute: 0),
                      alwaysUse24HourFormat: true,
                    )
                  : l.formatDecimal(hour),
            );
            expect(node.flagsCollection.isSelected, ui.Tristate.isTrue);
            rows.add((await t.runAsync(() => _selectionInk(t, masks!)))!);
            if ([0, 12, 9, 21, 8, 22].contains(hour)) {
              await _captureNative(t, 'r1_${cell}_$hour');
            }
            await semanticsTap(t, _key('label-${(hour + 1) % 24}'));
            expect(_live(t).time.hour, (hour + 1) % 24);
          }
          for (var minute = 0; minute < 60; minute++) {
            await _tap(t, _key('minute-control'));
            final a = minute * math.pi / 30 - math.pi / 2;
            await t.tapAt(center + Offset(math.cos(a), math.sin(a)) * 100);
            await t.pumpAndSettle();
            expect(_live(t).time.minute, minute);
          }
          await _action(t, false);
          expect(await result, isNull);
          final returns = <int>[];
          for (final hour in [0, 12, 9, 21]) {
            result = launch();
            await t.pumpAndSettle();
            await semanticsTap(t, _key('label-$hour'));
            await _action(t, true);
            returns.add((await result)!.hour * 60);
          }
          expect(returns, [0, 720, 540, 1260]);
          result = launch();
          await t.pumpAndSettle();
          await _tap(t, _key('entry-toggle'));
          await _captureNative(t, 'r1_${cell}_input');
          final fieldNode = t
              .getSemantics(_key('input-hour-sem'))
              .getSemanticsData();
          expect(
            fieldNode.label,
            contains(MaterialLocalizations.of(c).timePickerHourLabel),
          );
          expect(fieldNode.value, contains('21'));
          await _tap(t, _key('input-hour'));
          await _captureNative(t, 'r1_${cell}_focused_input');

          await t.enterText(_key('input-hour'), '24');
          await _action(t, true);
          expect(find.byType(B67RevisedPicker), findsOneWidget);
          await _captureNative(t, 'r1_${cell}_invalid_input');
          await t.enterText(_key('input-hour'), '00');
          await t.enterText(_key('input-minute'), '37');
          await t.testTextInput.receiveAction(TextInputAction.done);
          await t.pumpAndSettle();
          expect(find.byType(B67RevisedPicker), findsOneWidget);
          await _tap(t, _key('entry-toggle'));
          expect(_live(t).time, const TimeOfDay(hour: 0, minute: 37));
          await _tap(t, _key('entry-toggle'));
          await _action(t, true);
          expect(await result, const TimeOfDay(hour: 0, minute: 37));
          result = launch();
          await t.pumpAndSettle();
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(await result, isNull);
          _stored(h, 1260, writes);
          await _writeMetrics(t, cell, {
            'cell': cell,
            'all24SelectedInk': rows,
            'glyphPairs': 276,
            'selectedContrast': selectedContrast,
            'unselectedContrast': neutralContrast,
            'anchorReturns': returns,
            'prototypeWrites': 0,
            'entry': 'test-only from real page after native Cancel; no persistence bridge',
          });
          expect(t.takeException(), isNull);
        } finally {
          semantics.dispose();
        }
      });
    }
  }
}
