import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';

import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:azm_app/app/l10n/app_localizations.dart';

import '../../support/semantics_actions.dart';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/golden_harness.dart';
import '../../support/reminder_app_harness.dart';
import '../../support/reminder_test_support.dart';

// B65 reuses B64's calibrated real-route setup and local fake providers.
// Original B64 evidence remains archived; explicit native fixtures retain the control.
// Optional exports are external diagnostic files, never golden baselines.
const _output = String.fromEnvironment('B66_OUTPUT');
const _frame = Key('b64-frame');
const _id = 'b64-existing';

// SDK-specific inspection of the genuine Material dial, not a substitute UI.
Finder _part(String name) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
Finder get _dial =>
    find.descendant(of: _part('_Dial'), matching: find.byType(CustomPaint));
dynamic _painter(WidgetTester t) => t.widget<CustomPaint>(_dial).painter;

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  // The SDK header also has a double-tap recognizer. Finish its timeout before
  // switching hour/minute modes again; zero-time test loops are not user taps.
  await t.pump(const Duration(milliseconds: 350));
  await t.pumpAndSettle();
}

Future<void> _open(WidgetTester t) =>
    _tap(t, find.byKey(const Key('reminder-time-b64-existing')));

Future<ReminderAppHarness> _route(
  WidgetTester t,
  String lang,
  bool device24,
  double scale, {
  bool narrow = false,
  bool dark = false,
  bool nativeControl = false,
}) async {
  t.view
    ..physicalSize = narrow ? const Size(1080, 2340) : const Size(1264, 2736)
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  // Exercise the genuine shipping-default Material EN12 path.
  final h = ReminderAppHarness(
    nativeDialControl: nativeControl,
    locale: Locale(lang),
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
  // Reuse the harness's fake providers, but do not use pump's fresh MediaQuery:
  // it discards calibrated view metrics and the device clock preference.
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
  h.container.read(routerProvider).go(AzmRoutes.profilePath);
  await t.pumpAndSettle();
  await _tap(t, find.byKey(const Key('settings-general')));
  await _tap(t, find.byKey(const Key('settings-reminders')));
  expect(find.byKey(const Key('reminder-row-b64-existing')), findsOneWidget);
  final appContext = t.element(find.byType(AzmApp));
  expect(
    MediaQuery.viewPaddingOf(appContext).top,
    138 / t.view.devicePixelRatio,
  );
  expect(
    MediaQuery.viewPaddingOf(appContext).bottom,
    66 / t.view.devicePixelRatio,
  );
  expect(MediaQuery.alwaysUse24HourFormatOf(appContext), device24);
  await _open(t);
  final c = t.element(_dial);
  expect(Localizations.localeOf(c).languageCode, lang);
  expect(
    Directionality.of(c),
    lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );
  expect(MediaQuery.alwaysUse24HourFormatOf(c), device24 || lang == 'ar');
  expect(MediaQuery.textScalerOf(c).scale(10), 10 * scale);
  expect(MediaQuery.devicePixelRatioOf(c), narrow ? 3 : 2.975);
  // DialogRoute's SafeArea has consumed the physical insets by this point.
  expect(MediaQuery.viewPaddingOf(c), EdgeInsets.zero);
  final dialog = t.getRect(find.byType(Dialog));
  expect(dialog.top, greaterThanOrEqualTo(138 / t.view.devicePixelRatio));
  expect(
    dialog.bottom,
    lessThanOrEqualTo(
      (t.view.physicalSize.height - 66) / t.view.devicePixelRatio,
    ),
  );
  expect(
    t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
    const TimeOfDay(hour: 21, minute: 0),
  );
  expect(Theme.of(c).brightness, dark ? Brightness.dark : Brightness.light);
  expect(
    _painter(t).backgroundColor,
    dark
        ? Theme.of(c).colorScheme.surfaceContainerHighest
        : const Color(0xFFEEEEEE),
  );
  if (dark) expect(TimePickerTheme.of(c).dialBackgroundColor, isNull);
  expect(t.takeException(), isNull);
  return h;
}

// Offscreen option model at the real Material's global fractional placement.
// No replacement widget or production behavior is installed by this diagnostic.
Future<Map<String, Object?>> _modelInk(
  WidgetTester t,
  Finder text,
  TextPainter p,
  String label, {
  bool actual = false,
  bool centered = false,
  OutlinedBorder? shapeOverride,
}) async {
  final material = find
      .ancestor(of: text, matching: find.byType(Material))
      .first;
  final m = t.widget<Material>(material);
  final box = t.getRect(material);
  final d = t.view.devicePixelRatio;
  final left = (box.left * d).floor(), top = (box.top * d).floor();
  final size = Size(box.width, 120);
  final w = (size.width * d).ceil() + 20, h = (size.height * d).ceil() + 20;
  final origin = Offset(10 + (box.left * d - left), 10 + (box.top * d - top));
  Future<ByteData> pixels(bool clip) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..translate(origin.dx, origin.dy)
      ..scale(d);
    if (clip) {
      canvas.drawPath(
        (shapeOverride ?? m.shape!).getOuterPath(Offset.zero & box.size),
        Paint()..color = Colors.white,
      );
    } else {
      p.paint(
        canvas,
        actual
            ? t.getTopLeft(text) - box.topLeft
            : Offset(
                (box.width - p.width) / 2,
                centered
                    ? (box.height - math.min(p.height, box.height)) / 2
                    : 0,
              ),
      );
    }
    final pic = rec.endRecording();
    final img = await pic.toImage(w, h);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    pic.dispose();
    return bytes!;
  }

  final result = await t.runAsync(() async {
    // Color does not affect advances; isolate alpha on a transparent canvas.
    final old = p.text;
    p.text = TextSpan(
      text: label,
      style: (old as TextSpan).style!.copyWith(color: Colors.white),
    );
    p.layout(maxWidth: 52);
    final ink = await pixels(false), clip = await pixels(true);
    var count = 0, lost = 0, minX = w, maxX = -1, minY = h, maxY = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4 + 3;
        if (ink.getUint8(i) > 16) {
          count++;
          if (clip.getUint8(i) < 128) lost++;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    return <String, Object?>{
      'pixels': count,
      'outsideClip': lost,
      'inkBounds': [minX, minY, maxX + 1, maxY + 1],
      'clipRect': box.toString(),
      'shape': (shapeOverride ?? m.shape).toString(),
    };
  });
  return result!;
}

Future<Map<String, Object?>> _actualInk(
  WidgetTester t,
  String label, {
  bool input = false,
}) async {
  final f = find.text(label), w = t.widget<Text>(find.text(label));
  final r = t.renderObject<RenderParagraph>(f);
  final p = TextPainter(
    text: TextSpan(text: label, style: w.style),
    textDirection: TextDirection.ltr,
    textScaler: w.textScaler ?? MediaQuery.textScalerOf(t.element(f)),
  )..layout(maxWidth: r.size.width);
  expect(p.computeLineMetrics(), hasLength(1));
  expect(w.style!.fontSize, 17);
  expect(w.style!.fontFamily, 'Outfit');
  final raster = await _modelInk(t, f, p, label, actual: true);
  expect(
    raster['outsideClip'],
    0,
    reason:
        'full $label ink must survive actual rounded Material clip in ${input ? 'input' : 'dial'}',
  );
  final box = t.getRect(
    find.ancestor(of: f, matching: find.byType(Material)).first,
  );
  final d = t.view.devicePixelRatio;
  final bounds = <List<int>>[];
  await t.runAsync(() async {
    for (var char = 0; char < 2; char++) {
      final rec = ui.PictureRecorder(), size = Size(box.width, 120);
      final canvas = Canvas(rec)
        ..translate(
          10 + (box.left * d - (box.left * d).floor()),
          10 + (box.top * d - (box.top * d).floor()),
        )
        ..scale(d);
      p.text = TextSpan(
        style: w.style,
        children: [
          for (var i = 0; i < 2; i++)
            TextSpan(
              text: label[i],
              style: TextStyle(
                color: i == char ? Colors.white : Colors.transparent,
              ),
            ),
        ],
      );
      p.layout(maxWidth: 52);
      p.paint(canvas, Offset((box.width - p.width) / 2, 0));
      final pic = rec.endRecording(),
          width = (size.width * d).ceil() + 20,
          height = (size.height * d).ceil() + 20;
      final img = await pic.toImage(width, height),
          bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      var minX = width, maxX = -1, count = 0;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (bytes!.getUint8((y * width + x) * 4 + 3) > 16) {
            count++;
            minX = math.min(minX, x);
            maxX = math.max(maxX, x);
          }
        }
      }
      expect(count, greaterThan(0));
      bounds.add([minX, maxX, count]);
      img.dispose();
      pic.dispose();
    }
  });
  p.dispose();
  final gap = bounds[1][0] - bounds[0][1] - 1;
  expect(
    gap,
    greaterThanOrEqualTo(1),
    reason: '$label characters remain distinct at actual DPR',
  );
  return {
    ...raster,
    'characterBounds': bounds,
    'clearColumns': gap,
    'tracking': w.style!.letterSpacing,
    'lineHeightFactor': w.style!.height,
    'fontSize': w.style!.fontSize,
    'effectiveSize': (w.textScaler ?? MediaQuery.textScalerOf(t.element(f)))
        .scale(17),
  };
}

Future<void> _recordActual(
  WidgetTester t,
  String name, {
  bool input = false,
  bool? amSelected,
}) async {
  final data = <String, Object?>{
    'mode': input ? 'input' : 'dial',
    if (input) 'numericLayout': _numericLayout(t),
  };
  for (final label in ['AM', 'PM']) {
    data[label] = await _actualInk(t, label, input: input);
    final button = find
        .ancestor(of: find.text(label), matching: _part('_AmPmButton'))
        .first;
    expect(t.getSize(button).width, greaterThanOrEqualTo(48));
    expect(t.getSize(button).height, greaterThanOrEqualTo(48));
    final node = t.getSemantics(button).getSemanticsData();
    expect(node.hasAction(ui.SemanticsAction.tap), isTrue);
    final selected = amSelected == null
        ? (t.widget(_part('_Dial')) as dynamic).selectedTime.period ==
              (label == 'AM' ? DayPeriod.am : DayPeriod.pm)
        : (label == 'AM' ? amSelected : !amSelected);
    expect(node.flagsCollection.isChecked == ui.CheckedState.isTrue, selected);
    final w = t.widget<Text>(find.text(label));
    final m = t.widget<Material>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Material))
          .first,
    );
    final bg = m.color!.a == 0
        ? Theme.of(t.element(find.byType(TimePickerDialog))).colorScheme.surface
        : m.color!;
    final a = w.style!.color!.computeLuminance(), b = bg.computeLuminance();
    final contrast = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
    expect(contrast, greaterThanOrEqualTo(4.5));
    data['${label}Contrast'] = contrast;
  }
  if (_output.isNotEmpty) {
    await t.runAsync(() async {
      await Directory(_output).create(recursive: true);
      await File('$_output/$name.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      final img = await t
          .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
          .toImage(pixelRatio: t.view.devicePixelRatio);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$_output/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      img.dispose();
    });
  }
}

Future<void> _exportFrame(WidgetTester t, String name, Object? data) async {
  if (_output.isEmpty) return;
  await t.runAsync(() async {
    await Directory(_output).create(recursive: true);
    await File('$_output/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    final img = await t
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage(pixelRatio: t.view.devicePixelRatio);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$_output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

Map<String, Object?> _numericLayout(WidgetTester t) => {
  'dialog': t.getRect(find.byType(Dialog)).toString(),
  'fields': [
    for (final f in [
      find.byType(TextField).at(0),
      find.byType(TextField).at(1),
    ])
      {
        'rect': t.getRect(f).toString(),
        'style': t.widget<TextField>(f).style.toString(),
        'scaler17': MediaQuery.textScalerOf(t.element(f)).scale(17),
      },
  ],
};

Future<void> _action(WidgetTester t, bool confirm) async {
  final l = MaterialLocalizations.of(t.element(find.byType(TimePickerDialog)));
  await _tap(
    t,
    find.widgetWithText(
      TextButton,
      confirm ? l.okButtonLabel : l.cancelButtonLabel,
    ),
  );
}

void _stored(ReminderAppHarness h, int minute) {
  final rows = decodeReminderDocument(h.store.raw).document.reminders;
  expect(rows, hasLength(1));
  expect(rows.single.id, _id);
  expect(rows.single.minuteOfDay, minute);
  expect(rows.single.weekdays.toSet(), {3, 5});
  expect(rows.single.enabled, isTrue);
  expect(h.scheduler.requestCount, 0);
  expect(h.scheduler.openSettingsCount, 0);
}

// Counterfactual option measurements preserve the live font/tracking/scaler.
// They do not install any candidate theme into the app.
Future<Map<String, Object?>> _inputOptions(WidgetTester t) async {
  final result = <String, Object?>{};
  for (final label in ['AM', 'PM']) {
    final f = find.text(label), text = t.widget<Text>(find.text(label));
    final material = find
        .ancestor(of: f, matching: find.byType(Material))
        .first;
    final shape = t.widget<Material>(material).shape! as RoundedRectangleBorder;
    final radius = shape.borderRadius.resolve(TextDirection.ltr);
    final rows = <Object?>[];
    for (final option in [
      'original',
      'radius6',
      'radius4',
      'radius0',
      'height1.34',
      'height1.325',
      'height1.30',
      'height1.29',
      'height1.28',
      'height1.275',
      'height1.26',
      'height1.25',
    ]) {
      final height = option.startsWith('height')
          ? double.parse(option.substring(6))
          : text.style!.height;
      var candidate = shape;
      if (option.startsWith('radius')) {
        final r = Radius.circular(double.parse(option.substring(6)));
        candidate = shape.copyWith(
          borderRadius: BorderRadius.only(
            topLeft: radius.topLeft == Radius.zero ? Radius.zero : r,
            topRight: radius.topRight == Radius.zero ? Radius.zero : r,
            bottomLeft: radius.bottomLeft == Radius.zero ? Radius.zero : r,
            bottomRight: radius.bottomRight == Radius.zero ? Radius.zero : r,
          ),
        );
      }
      final p = TextPainter(
        text: TextSpan(
          text: label,
          style: text.style!.copyWith(height: height),
        ),
        textDirection: TextDirection.ltr,
        textScaler: text.textScaler ?? MediaQuery.textScalerOf(t.element(f)),
      )..layout(maxWidth: 52);
      final data = await _modelInk(
        t,
        f,
        p,
        label,
        centered: true,
        shapeOverride: candidate,
      );
      rows.add({
        'option': option,
        'height': height,
        'lineHeight': p.height,
        ...data,
      });
      p.dispose();
    }
    result[label] = rows;
  }
  return result;
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  if (const bool.fromEnvironment('B66_DIAGNOSTIC')) {
    testWidgets('B66 smallest missing AM clip boundary', (t) async {
      await _route(t, 'en', false, 2, narrow: true, nativeControl: false);
      final out = <String, Object?>{};
      for (final label in ['AM', 'PM']) {
        final f = find.text(label);
        final w = t.widget<Text>(f);
        final r = t.renderObject<RenderParagraph>(f);
        final c = t.element(f);
        final rows = <Object?>[];
        for (final tracking in [0.0, -0.75, -1.0, -1.8429336547851562]) {
          final p = TextPainter(
            text: TextSpan(
              text: label,
              style: w.style!.copyWith(letterSpacing: tracking),
            ),
            textDirection: TextDirection.ltr,
            textScaler: w.textScaler ?? MediaQuery.textScalerOf(c),
          )..layout(maxWidth: r.size.width);
          final raster = await _modelInk(t, f, p, label, actual: true);
          rows.add({
            'raster': raster,
            'tracking': tracking,
            'lines': p.computeLineMetrics().length,
            'width': p.width,
            'height': p.height,
            'lineWidths': p.computeLineMetrics().map((l) => l.width).toList(),
          });
          p.dispose();
        }
        out[label] = {
          'style': w.style.toString(),
          'paragraphSize': r.size.toString(),
          'global': t.getRect(f).toString(),
          'boxes': r
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 2),
              )
              .map((b) => b.toString())
              .toList(),
          'options': rows,
        };
      }
      // This supplements retained Windows screenshots; no new baseline matrix.
      if (_output.isNotEmpty) {
        await t.runAsync(() async {
          await Directory(_output).create(recursive: true);
          await File('$_output/boundary.json')
              .writeAsString(const JsonEncoder.withIndent('  ').convert(out));
          final r = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
          final img = await r.toImage(pixelRatio: t.view.devicePixelRatio);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          await File('$_output/boundary.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          img.dispose();
        });
      }
      debugPrint(jsonEncode(out));
    });
  }
  if (const bool.fromEnvironment('B66_INPUT_OPTIONS')) {
    for (final scale in [1.0, 2.0]) {
      for (final narrow in [false, true]) {
        for (final dark in [false, true]) {
          testWidgets('B66 input option ${scale}_${narrow}_$dark', (t) async {
            await _route(t, 'en', false, scale, narrow: narrow, dark: dark);
            await _tap(t, find.byIcon(Icons.keyboard_outlined));
            final result = <String, Object?>{};
            result['pm'] = await _inputOptions(t);
            result['numericLayout'] = _numericLayout(t);
            await _exportFrame(
              t,
              'original_${scale}_${narrow}_${dark}_pm_input',
              result['pm'],
            );
            await _tap(t, find.text('AM'));
            result['am'] = await _inputOptions(t);
            await _exportFrame(
              t,
              'original_${scale}_${narrow}_${dark}_am_input',
              result['am'],
            );
            if (_output.isNotEmpty) {
              await t.runAsync(() async {
                await Directory(_output).create(recursive: true);
                await File('$_output/options_${scale}_${narrow}_$dark.json')
                    .writeAsString(
                      const JsonEncoder.withIndent('  ').convert(result),
                    );
              });
            }
          });
        }
      }
    }
  }
  for (final scale in [1.0, 2.0]) {
    for (final narrow in [false, true]) {
      for (final dark in [false, true]) {
        final name =
            'b66_en12_text${(scale * 100).round()}_${narrow ? 'narrow' : 'capture'}_${dark ? 'dark' : 'light'}';
        testWidgets('$name full ink both periods and real card controls', (
          t,
        ) async {
          final semantics = t.ensureSemantics();
          try {
            final h = await _route(
              t,
              'en',
              false,
              scale,
              narrow: narrow,
              dark: dark,
            );
            final writes = h.store.writeCount,
                schedules = h.scheduler.scheduleCount,
                cancels = h.scheduler.cancelCount;
            await _recordActual(t, '${name}_pm');
            await _tap(t, find.text('AM'));
            await _recordActual(t, '${name}_am');
            await _action(t, false);
            _stored(h, 1260);
            expect(h.store.writeCount, writes);
            expect(h.scheduler.scheduleCount, schedules);
            expect(h.scheduler.cancelCount, cancels);
            await _open(t);
            await _tap(t, find.text('AM'));
            await t.binding.handlePopRoute();
            await t.pumpAndSettle();
            _stored(h, 1260);
            expect(h.store.writeCount, writes);
            for (final am in [true, false]) {
              await _open(t);
              final f = find
                  .ancestor(
                    of: find.text(am ? 'AM' : 'PM'),
                    matching: _part('_AmPmButton'),
                  )
                  .first;
              await semanticsTap(t, f);
              await _action(t, true);
              _stored(h, am ? 540 : 1260);
              expect(h.store.writeCount, writes + (am ? 1 : 2));
            }
            await _open(t);
            final rect = t.getRect(_dial),
                radius = t.getRect(_dial).shortestSide / 2 - 28;
            await t.tapAt(
              rect.center + Offset(-math.sqrt(3) / 2 * radius, radius / 2),
            );
            await t.pumpAndSettle();
            await t.tapAt(t.getRect(_dial).center + Offset(0, radius));
            await t.pumpAndSettle();
            expect(_painter(t).selectedValue, 30);
            await _tap(t, find.byIcon(Icons.keyboard_outlined));
            expect(find.byType(TextField), findsNWidgets(2));
            for (final label in ['AM', 'PM']) {
              await _actualInk(t, label, input: true);
            }
            await _tap(t, find.byIcon(Icons.access_time));
            await _action(t, false);
            _stored(h, 1260);
            expect(h.store.writeCount, writes + 2);
            expect(t.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        });
      }
    }
  }
  for (final scale in [1.0, 2.0]) {
    for (final narrow in [false, true]) {
      for (final dark in [false, true]) {
        final name = 'b66r1_${scale}_${narrow}_$dark';
        testWidgets(
          '$name actual input complete ink periods save cancel Back',
          (t) async {
            final semantics = t.ensureSemantics();
            try {
              final h = await _route(
                t,
                'en',
                false,
                scale,
                narrow: narrow,
                dark: dark,
              );
              final writes = h.store.writeCount,
                  schedules = h.scheduler.scheduleCount,
                  cancels = h.scheduler.cancelCount;
              await _tap(t, find.byIcon(Icons.keyboard_outlined));
              expect(find.byType(TextField), findsNWidgets(2));
              await _recordActual(
                t,
                '${name}_pm_input',
                input: true,
                amSelected: false,
              );
              await _tap(t, find.text('AM'));
              await _recordActual(
                t,
                '${name}_am_input',
                input: true,
                amSelected: true,
              );
              await _action(t, false);
              _stored(h, 1260);
              expect(h.store.writeCount, writes);
              expect(h.scheduler.scheduleCount, schedules);
              expect(h.scheduler.cancelCount, cancels);
              await _open(t);
              await _tap(t, find.byIcon(Icons.keyboard_outlined));
              await _tap(t, find.text('AM'));
              await t.binding.handlePopRoute();
              await t.pumpAndSettle();
              _stored(h, 1260);
              expect(h.store.writeCount, writes);
              expect(h.scheduler.scheduleCount, schedules);
              expect(h.scheduler.cancelCount, cancels);
              for (final am in [true, false]) {
                await _open(t);
                await _tap(t, find.byIcon(Icons.keyboard_outlined));
                final f = find
                    .ancestor(
                      of: find.text(am ? 'AM' : 'PM'),
                      matching: _part('_AmPmButton'),
                    )
                    .first;
                await semanticsTap(t, f);
                await _action(t, true);
                _stored(h, am ? 540 : 1260);
                expect(h.store.writeCount, writes + (am ? 1 : 2));
              }
              await _open(t);
              await _tap(t, find.byIcon(Icons.keyboard_outlined));
              await _tap(t, find.text('AM'));
              await _tap(t, find.byIcon(Icons.access_time));
              expect(_painter(t).selectedValue, 9);
              await _recordActual(t, '${name}_am_returned_dial');
              await _action(t, false);
              _stored(h, 1260);
              expect(h.store.writeCount, writes + 2);
              expect(t.takeException(), isNull);
            } finally {
              semantics.dispose();
            }
          },
        );
      }
    }
  }
  for (final narrow in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets(
        'B66 shared EN12 editor 200% ${narrow ? 'narrow' : 'capture'} ${dark ? 'dark' : 'light'} draft cancel abandon input Save',
        (t) async {
          final h = await _route(t, 'en', false, 2, narrow: narrow, dark: dark);
          await _action(t, false);
          final writes = h.store.writeCount,
              schedules = h.scheduler.scheduleCount;
          final repeat = AppL10n.of(
            t.element(find.byKey(const Key('reminder-row-b64-existing'))),
          ).rp5bReminderRepeat;
          Future<void> edit() => _tap(t, find.text(repeat));
          Future<void> pick() =>
              _tap(t, find.byKey(const Key('reminder-editor-time')));
          void initial(int hour, int minute) => expect(
            t
                .widget<TimePickerDialog>(find.byType(TimePickerDialog))
                .initialTime,
            TimeOfDay(hour: hour, minute: minute),
          );
          await edit();
          await pick();
          await _tap(t, find.text('AM'));
          await _action(t, true);
          _stored(h, 1260);
          expect(h.store.writeCount, writes);
          expect(h.scheduler.scheduleCount, schedules);
          await pick();
          initial(9, 0);
          await _tap(t, find.text('PM'));
          await _action(t, false);
          await pick();
          initial(9, 0);
          await _action(t, false);
          await _tap(t, find.byType(BackButton).last);
          _stored(h, 1260);
          expect(h.store.writeCount, writes);
          await edit();
          await pick();
          initial(21, 0);
          await _tap(t, find.byIcon(Icons.keyboard_outlined));
          final fields = find.byType(TextField);
          expect(fields, findsNWidgets(2));
          final c = t.element(fields.first);
          // Native input owns a noScaling descendant; the route retains scale2.
          expect(
            MediaQuery.textScalerOf(t.element(find.byType(TimePickerDialog)))
                .scale(17),
            34,
          );
          expect(MediaQuery.textScalerOf(c).scale(17), 17);
          await t.enterText(fields.at(0), '13');
          await t.enterText(fields.at(1), '75');
          await _action(t, true);
          expect(find.byType(TimePickerDialog), findsOneWidget);
          expect(h.store.writeCount, writes);
          await t.enterText(fields.at(0), '9');
          await t.enterText(fields.at(1), '37');
          await _tap(t, find.text('AM'));
          await _action(t, true);
          _stored(h, 1260);
          expect(h.store.writeCount, writes);
          await pick();
          initial(9, 37);
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
          expect(h.store.writeCount, writes);
          await _tap(t, find.byKey(const Key('reminder-editor-save')));
          _stored(h, 577);
          expect(h.store.writeCount, writes + 1);
          await _open(t);
          initial(9, 37);
          await _action(t, false);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
