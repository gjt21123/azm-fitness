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

import 'package:azm_app/features/reminders/presentation/standard_arabic_reminder_picker.dart';
import 'package:azm_app/features/reminders/presentation/large_text_reminder_picker.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';

// Current production control and explicitly isolated prototype. No activation
// define/provider changes production routing; no golden baseline is updated.
const _output = String.fromEnvironment('B67_SHIPPING_OUTPUT');
const _frame = Key('b67-frame');
const _id = 'b67-existing';
Finder _part(String name) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
Finder get _native =>
    find.descendant(of: _part('_Dial'), matching: find.byType(CustomPaint));
dynamic _paint(WidgetTester t) => t.widget<CustomPaint>(_native).painter;
Finder _key(String key) => find.byKey(Key('reminder-standard-$key'));
StandardArabicReminderDial _live(WidgetTester t) =>
    t.widget<StandardArabicReminderDial>(
      find.byType(StandardArabicReminderDial),
    );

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

Future<void> _framePump(
  WidgetTester t,
  ReminderAppHarness h,
  double scale,
  bool device24,
) async {
  await t.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(t.view).copyWith(
        textScaler: TextScaler.linear(scale),
        alwaysUse24HourFormat: device24,
      ),
      child: UncontrolledProviderScope(
        container: h.container,
        child: const RepaintBoundary(key: _frame, child: AzmApp()),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<ReminderAppHarness> _route(
  WidgetTester t, {
  bool narrow = false,
  bool dark = false,
  bool device24 = false,
  String lang = 'ar',
  double scale = 1,
  Size? physical,
  Type expected = StandardArabicReminderPicker,
}) async {
  t.view
    ..physicalSize =
        physical ?? (narrow ? const Size(1080, 2340) : const Size(1264, 2736))
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  // No picker provider override: this is the actual shipping-default route.
  final h = ReminderAppHarness(
    locale: Locale(lang),
    store: InMemoryReminderStore(
      storedReminders(<Reminder>[
        Reminder(id: _id, minuteOfDay: 1260, weekdays: <int>[3, 5]),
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
  await _framePump(t, h, scale, device24);
  h.container.read(routerProvider).go(AzmRoutes.profilePath);
  await t.pumpAndSettle();
  await _tap(t, find.byKey(const Key('settings-general')));
  await _tap(t, find.byKey(const Key('settings-reminders')));
  await _open(t);
  expect(find.byType(expected), findsOneWidget);
  final c = t.element(find.byType(expected));
  expect(Localizations.localeOf(c).languageCode, lang);
  expect(
    Directionality.of(c),
    lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );
  expect(MediaQuery.textScalerOf(c).scale(17), closeTo(17 * scale, .001));
  expect(MediaQuery.alwaysUse24HourFormatOf(c), device24 || lang == 'ar');
  expect(t.takeException(), isNull);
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
    'backgroundTimeSlotPx': _rect(
      t.getRect(
        find
            .ancestor(
              of: find.byKey(const Key('reminder-time-b67-existing')),
              matching: find.byType(Expanded),
            )
            .first,
      ),
      t.view.devicePixelRatio,
    ),
    'backgroundTimeText': t
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('reminder-time-b67-existing')),
            matching: find.byType(Text),
          ),
        )
        .data,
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
  debugPrint('B67_SHIPPING_FRAME ${jsonEncode(data)}');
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
          as StandardReminderSelection;
  final origin = Offset(
    (r.left * d).floorToDouble(),
    (r.top * d).floorToDouble(),
  );
  final rec = ui.PictureRecorder(),
      canvas = Canvas(rec)
        ..scale(d)
        ..translate(r.left - origin.dx / d, r.top - origin.dy / d);
  StandardReminderSelection(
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
  debugPrint('B67_SHIPPING_METRICS ${jsonEncode(metrics)}');
  if (_output.isEmpty) return;
  await t.runAsync(
    () =>
        File('$_output/shipping_${cell}_metrics.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(metrics)),
  );
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

Future<String> _hour(WidgetTester t, int value, {bool semantic = false}) async {
  await _tap(t, _key('hour-control'));
  if (semantic) {
    await semanticsTap(t, _key('label-$value'));
  } else {
    final r = t.getRect(_key('dial')),
        angle = value % 12 * math.pi / 6 - math.pi / 2,
        radius = (value == 0 || value >= 13) ? 72.0 : 100.0;
    final point = r.center + Offset(math.cos(angle), math.sin(angle)) * radius;
    expect(
      (t.getCenter(_key('label-$value')) - point).distance,
      lessThan(.001),
    );
    await t.tapAt(point);
    await t.pumpAndSettle();
  }
  expect(_live(t).time.hour, value);
  await _tap(t, _key('hour-control'));
  final l = MaterialLocalizations.of(t.element(_key('dial'))),
      node = t.getSemantics(_key('label-$value')).getSemanticsData();
  expect(
    node.value,
    value == 0
        ? l.formatHour(
            const TimeOfDay(hour: 0, minute: 0),
            alwaysUse24HourFormat: true,
          )
        : l.formatDecimal(value),
  );
  expect(node.flagsCollection.isSelected, ui.Tristate.isTrue);
  expect(
    t.getSemantics(_key('header')).getSemanticsData().label,
    contains(l.formatTimeOfDay(_live(t).time, alwaysUse24HourFormat: true)),
  );
  return node.value;
}

bool _nearColor(int actual, int expected) => [0, 8, 16, 24].every(
  (shift) =>
      (((actual >> shift) & 255) - ((expected >> shift) & 255)).abs() <= 2,
);

Future<Map<String, Object?>> _minutePaint(WidgetTester t) async {
  final d = t.view.devicePixelRatio,
      w = t.view.physicalSize.width.round(),
      f = find.descendant(of: _key('label-35'), matching: find.byType(Text)),
      label = t.getRect(f),
      r = t.getRect(_key('dial')),
      a = 37 * math.pi / 30 - math.pi / 2,
      center = (r.center + Offset(math.cos(a), math.sin(a)) * 100) * d,
      theme = Theme.of(t.element(f));
  final frame = await t
          .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
          .toImage(pixelRatio: d),
      rgba = await frame.toByteData(format: ui.ImageByteFormat.rawRgba),
      insideForeground = theme.colorScheme.onPrimary.toARGB32(),
      outsideForeground = theme.colorScheme.onSurface.toARGB32();
  var inside = 0, outside = 0, lowContrastInside = 0;
  for (var yy = (label.top * d).ceil(); yy < (label.bottom * d).floor(); yy++) {
    for (
      var xx = (label.left * d).ceil();
      xx < (label.right * d).floor();
      xx++
    ) {
      final i = (yy * w + xx) * 4,
          pixel =
              (rgba!.getUint8(i + 3) << 24) |
              (rgba.getUint8(i) << 16) |
              (rgba.getUint8(i + 1) << 8) |
              rgba.getUint8(i + 2),
          distance = (Offset(xx + .5, yy + .5) - center).distance;
      // Stay two physical pixels from the antialiased disk edge. Count actual
      // solid glyph ink; no standalone font-mask/compositor alignment assumed.
      if (distance < 16 * d - 2) {
        if (_nearColor(pixel, insideForeground)) inside++;
        if (_nearColor(pixel, outsideForeground)) lowContrastInside++;
      }
      if (distance > 16 * d + 2 && _nearColor(pixel, outsideForeground)) {
        outside++;
      }
    }
  }
  final result = <String, Object?>{
    'minute': 37,
    'neighborLabel': 35,
    'opaqueInsidePixels': inside,
    'opaqueOutsidePixels': outside,
    'lowContrastInsidePixels': lowContrastInside,
    'insideForeground': insideForeground.toRadixString(16),
    'outsideForeground': outsideForeground.toRadixString(16),
  };
  if (_output.isNotEmpty) {
    await Directory(_output).create(recursive: true);
    final name =
        'minute37_${t.view.physicalSize.width}_${theme.brightness.name}';
    await File('$_output/$name.png').writeAsBytes(
      (await frame.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List(),
    );
    await File('$_output/$name.json').writeAsString(jsonEncode(result));
  }
  frame.dispose();
  expect(
    inside,
    greaterThan(0),
    reason: 'neighbor35 needs selected ink over disk37',
  );
  expect(outside, greaterThan(0));
  expect(
    lowContrastInside,
    0,
    reason: 'no solid low-contrast neighbor ink over disk37',
  );
  return result;
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final narrow in [false, true]) {
    for (final dark in [false, true]) {
      for (final device24 in [false, true]) {
        final cell =
            '${narrow ? 'narrow' : 'capture'}_${dark ? 'dark' : 'light'}_device${device24 ? 24 : 12}';
        testWidgets(
          'B67 default $cell all24 pointer/semantic save/reopen and ink',
          (t) async {
            final sem = t.ensureSemantics();
            try {
              final h = await _route(
                t,
                narrow: narrow,
                dark: dark,
                device24: device24,
              );
              var writes = h.store.writeCount;
              if (!device24) {
                await _captureNative(t, 'shipping_${cell}_dial');
                await _tap(t, _key('entry-toggle'));
                await _captureNative(t, 'shipping_${cell}_input');
                await _tap(t, _key('input-hour'));
                await _captureNative(t, 'shipping_${cell}_focused_input');
                await t.enterText(_key('input-hour'), '24');
                await _action(t, true);
                await _captureNative(t, 'shipping_${cell}_invalid_input');
                await _action(t, false);
                _stored(h, 1260, writes);
                await _open(t);
              }
              final c = t.element(_key('dial')),
                  scheme = Theme.of(t.element(_key('dial'))).colorScheme;
              final paint =
                  t
                          .widget<CustomPaint>(
                            find.descendant(
                              of: _key('dial'),
                              matching: find.byType(CustomPaint),
                            ),
                          )
                          .painter!
                      as StandardReminderSelection;
              final selected = t
                  .widget<Text>(
                    find.descendant(
                      of: _key('label-21'),
                      matching: find.byType(Text),
                    ),
                  )
                  .style!;
              final unselected = t
                  .widget<Text>(
                    find.descendant(
                      of: _key('label-9'),
                      matching: find.byType(Text),
                    ),
                  )
                  .style!;
              final selectedContrast = _contrast(selected.color!, paint.accent),
                  unselectedContrast = _contrast(unselected.color!, paint.face);
              expect(selectedContrast, greaterThanOrEqualTo(4.5));
              expect(unselectedContrast, greaterThanOrEqualTo(4.5));
              expect(selected.fontSize, 17);
              expect(MediaQuery.textScalerOf(c).scale(17), 17);
              expect(scheme.primary, paint.accent);
              final masks = await t.runAsync(() => _masks(t));
              final rows = <Map<String, Object?>>[],
                  savedSelections = <Map<String, Object?>>[];
              for (var a = 0; a < 24; a++) {
                for (var b = a + 1; b < 24; b++) {
                  expect(masks![a]!.intersection(masks[b]!), isEmpty);
                }
              }
              for (final semantic in [false, true]) {
                for (var hour = 0; hour < 24; hour++) {
                  final announced = await _hour(t, hour, semantic: semantic);
                  if (!semantic) {
                    rows.add(
                      (await t.runAsync(() => _selectionInk(t, masks!)))!,
                    );
                    if (!device24 && [0, 12, 8, 22].contains(hour)) {
                      await _captureNative(t, 'shipping_${cell}_$hour');
                    }
                  }
                  await _action(t, true);
                  _stored(h, hour * 60, ++writes);
                  await _open(t);
                  expect(
                    t
                        .widget<StandardArabicReminderPicker>(
                          find.byType(StandardArabicReminderPicker),
                        )
                        .initial,
                    TimeOfDay(hour: hour, minute: 0),
                  );
                  final saved = decodeReminderDocument(h.store.raw)
                      .document
                      .reminders
                      .single;
                  final reopened = t
                      .widget<StandardArabicReminderPicker>(
                        find.byType(StandardArabicReminderPicker),
                      )
                      .initial;
                  savedSelections.add({
                    'input': semantic ? 'semantics' : 'pointer',
                    'expectedHour': hour,
                    'semanticValue': announced,
                    'savedMinute': saved.minuteOfDay,
                    'reopenedMinute': reopened.hour * 60 + reopened.minute,
                    'id': saved.id,
                    'days': saved.weekdays,
                    'enabled': saved.enabled,
                  });
                }
              }
              await _hour(t, 0);
              final schedules = h.scheduler.scheduleCount,
                  cancels = h.scheduler.cancelCount;
              await _action(t, false);
              _stored(h, 1380, writes);
              expect(h.scheduler.scheduleCount, schedules);
              expect(h.scheduler.cancelCount, cancels);
              await _open(t);
              await _hour(t, 12);
              await t.binding.handlePopRoute();
              await t.pumpAndSettle();
              _stored(h, 1380, writes);
              await _open(t);
              final center = t.getRect(_key('dial')).center;
              for (var m = 0; m < 60; m++) {
                await _tap(t, _key('minute-control'));
                final a = m * math.pi / 30 - math.pi / 2;
                await t.tapAt(center + Offset(math.cos(a), math.sin(a)) * 100);
                await t.pumpAndSettle();
                expect(_live(t).time.minute, m);
              }
              await _action(t, true);
              _stored(h, 23 * 60 + 59, ++writes);
              await _open(t);
              expect(
                t
                    .widget<StandardArabicReminderPicker>(
                      find.byType(StandardArabicReminderPicker),
                    )
                    .initial,
                const TimeOfDay(hour: 23, minute: 59),
              );
              await _tap(t, _key('entry-toggle'));
              await t.enterText(_key('input-hour'), '24');
              await _action(t, true);
              expect(find.byType(StandardArabicReminderPicker), findsOneWidget);
              _stored(h, 1439, writes);
              await t.enterText(_key('input-hour'), '00');
              await t.enterText(_key('input-minute'), '37');
              t.testTextInput.updateEditingValue(
                const TextEditingValue(
                  text: '37',
                  selection: TextSelection(baseOffset: 0, extentOffset: 1),
                ),
              );
              await t.pump();
              await _tap(t, _key('entry-toggle'));
              expect(_live(t).time, const TimeOfDay(hour: 0, minute: 37));
              await _tap(t, _key('entry-toggle'));
              expect(
                t.widget<TextField>(_key('input-minute')).controller!.selection,
                const TextSelection(baseOffset: 0, extentOffset: 1),
              );
              final confirm = find.widgetWithText(
                TextButton,
                MaterialLocalizations.of(t.element(find.byType(Dialog)))
                    .okButtonLabel,
              );
              await t.ensureVisible(confirm);
              await t.tap(confirm);
              await t.tap(confirm, warnIfMissed: false);
              await t.pumpAndSettle();
              _stored(h, 37, ++writes);
              expect(
                find.byKey(const Key('reminder-row-b67-existing')),
                findsOneWidget,
              );
              await _open(t);
              expect(
                t
                    .widget<StandardArabicReminderPicker>(
                      find.byType(StandardArabicReminderPicker),
                    )
                    .initial,
                const TimeOfDay(hour: 0, minute: 37),
              );
              await _action(t, false);
              await _writeMetrics(t, cell, {
                'cell': cell,
                'entry':
                    'actual shipping default Settings/General/reminders/card',
                'all24SelectedInk': rows,
                'pointerSemanticSaves': 48,
                'savedSelections': savedSelections,
                'glyphPairs': 276,
                'selectedContrast': selectedContrast,
                'unselectedContrast': unselectedContrast,
                'writes': writes,
                'finalStored': 37,
                'reopen': true,
              });
              expect(t.takeException(), isNull);
            } finally {
              sem.dispose();
            }
          },
        );
      }
    }
  }
  for (final narrow in [false, true]) {
    for (final scale in [.8, 1.1, 1.25, 1.5, 1.599]) {
      testWidgets(
        'B67 retains intermediate Material narrow$narrow scale$scale',
        (t) async {
          final h = await _route(
            t,
            narrow: narrow,
            scale: scale,
            expected: TimePickerDialog,
          );
          final writes = h.store.writeCount;
          await _nativeHour(t, 0);
          await _action(t, true);
          _stored(h, 0, writes + 1);
          await _open(t);
          expect(
            t
                .widget<TimePickerDialog>(find.byType(TimePickerDialog))
                .initialTime,
            const TimeOfDay(hour: 0, minute: 0),
          );
          await _action(t, false);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
  for (final lang in ['ar', 'en']) {
    for (final scale in [1.6, 2.0]) {
      for (final device24 in [false, true]) {
        final large = lang == 'ar' || device24;
        testWidgets('B67 retains B65/B66 $lang $scale device24$device24', (
          t,
        ) async {
          await _route(
            t,
            narrow: true,
            dark: true,
            lang: lang,
            scale: scale,
            device24: device24,
            expected: large ? LargeTextReminderPicker : TimePickerDialog,
          );
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        });
      }
    }
  }
  for (final device24 in [false, true]) {
    testWidgets('B67 English normal stays Material device24$device24', (
      t,
    ) async {
      await _route(
        t,
        narrow: true,
        lang: 'en',
        device24: device24,
        expected: TimePickerDialog,
      );
      await _action(t, false);
    });
  }
  for (final size in [
    const Size(960, 2340),
    const Size(1080, 1500),
    const Size(2340, 1080),
  ]) {
    testWidgets('B67 retains Material unsupported viewport$size', (t) async {
      await _route(t, narrow: true, physical: size, expected: TimePickerDialog);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
  for (final dark in [false, true]) {
    testWidgets('B67 real editor dark$dark draft/cancel/abandon/save', (
      t,
    ) async {
      final h = await _route(t, narrow: true, dark: dark);
      await _action(t, false);
      final writes = h.store.writeCount;
      final repeat = AppL10n.of(
        t.element(find.byKey(const Key('reminder-row-b67-existing'))),
      ).rp5bReminderRepeat;
      Future<void> edit() => _tap(t, find.text(repeat));
      Future<void> pick() =>
          _tap(t, find.byKey(const Key('reminder-editor-time')));
      await edit();
      await pick();
      await _hour(t, 0);
      await _action(t, true);
      _stored(h, 1260, writes);
      await pick();
      expect(
        t
            .widget<StandardArabicReminderPicker>(
              find.byType(StandardArabicReminderPicker),
            )
            .initial,
        const TimeOfDay(hour: 0, minute: 0),
      );
      await _hour(t, 12);
      await _action(t, false);
      await pick();
      expect(
        t
            .widget<StandardArabicReminderPicker>(
              find.byType(StandardArabicReminderPicker),
            )
            .initial,
        const TimeOfDay(hour: 0, minute: 0),
      );
      await _action(t, false);
      await _tap(t, find.byType(BackButton).last);
      _stored(h, 1260, writes);
      await edit();
      await pick();
      expect(
        t
            .widget<StandardArabicReminderPicker>(
              find.byType(StandardArabicReminderPicker),
            )
            .initial,
        const TimeOfDay(hour: 21, minute: 0),
      );
      await _hour(t, 12);
      await _action(t, true);
      await _tap(t, find.byKey(const Key('reminder-editor-save')));
      _stored(h, 720, writes + 1);
      await _open(t);
      expect(
        t
            .widget<StandardArabicReminderPicker>(
              find.byType(StandardArabicReminderPicker),
            )
            .initial,
        const TimeOfDay(hour: 12, minute: 0),
      );
      await _action(t, false);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('B67 keyboard viewport scroll preserves draft and one save', (
    t,
  ) async {
    final h = await _route(t, narrow: true);
    final writes = h.store.writeCount;
    await _tap(t, _key('entry-toggle'));
    await t.enterText(_key('input-hour'), '00');
    await t.enterText(_key('input-minute'), '37');
    t.view.viewInsets = const FakeViewPadding(bottom: 1350);
    await _framePump(t, h, 1, false);
    await _tap(t, _key('entry-toggle'));
    expect(_live(t).time, const TimeOfDay(hour: 0, minute: 37));
    await _action(t, true);
    _stored(h, 37, writes + 1);
    expect(t.takeException(), isNull);
  });
  for (final narrow in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets('B67 minute glyph contrast narrow$narrow dark$dark', (
        t,
      ) async {
        final h = await _route(t, narrow: narrow, dark: dark);
        final writes = h.store.writeCount;
        await _tap(t, _key('minute-control'));
        final center = t.getRect(_key('dial')).center,
            a = 37 * math.pi / 30 - math.pi / 2;
        await t.tapAt(center + Offset(math.cos(a), math.sin(a)) * 100);
        await t.pumpAndSettle();
        final measured = await t.runAsync(() => _minutePaint(t));
        debugPrint('B67_MINUTE_PAINT ${jsonEncode(measured)}');
        await _action(t, true);
        _stored(h, 21 * 60 + 37, writes + 1);
        expect(t.takeException(), isNull);
      });
    }
  }
}
