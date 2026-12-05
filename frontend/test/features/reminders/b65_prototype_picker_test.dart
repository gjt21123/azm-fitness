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
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:azm_app/features/reminders/presentation/large_text_reminder_picker.dart';
import 'package:azm_app/features/reminders/presentation/standard_arabic_reminder_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/golden_harness.dart';
import '../../support/reminder_app_harness.dart';
import '../../support/reminder_test_support.dart';

// B65 reuses B64's calibrated real-route setup and local fake providers.
// Original B64 evidence remains archived; this suite exercises default shipping routing.
// Optional exports are external diagnostic files, never golden baselines.
const _output = String.fromEnvironment('B65_PICKER_OUTPUT');
const _frame = Key('b64-frame');
const _id = 'b64-existing';

Finder get _dial => find.byKey(const Key('b65-dial'));
ReminderLargeTextDial _live(WidgetTester t) =>
    t.widget<ReminderLargeTextDial>(find.byType(ReminderLargeTextDial));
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
  bool expectPrototype = true,
}) async {
  t.view
    ..physicalSize = narrow ? const Size(1080, 2340) : const Size(1264, 2736)
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  final h = ReminderAppHarness(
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
  if (!expectPrototype) {
    final standard = lang == 'ar' && scale == 1;
    final picker = standard
        ? find.byType(StandardArabicReminderPicker)
        : find.byType(TimePickerDialog);
    expect(picker, findsOneWidget);
    expect(find.byType(LargeTextReminderPicker), findsNothing);
    final context = t.element(picker);
    expect(MediaQuery.textScalerOf(context).scale(17), 17 * scale);
    return h;
  }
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
    t
        .widget<LargeTextReminderPicker>(find.byType(LargeTextReminderPicker))
        .initial,
    const TimeOfDay(hour: 21, minute: 0),
  );
  expect(Theme.of(c).brightness, dark ? Brightness.dark : Brightness.light);
  expect(
    _live(t).face,
    dark
        ? Theme.of(c).colorScheme.surfaceContainerHighest
        : const Color(0xffeeeeee),
  );
  expect(t.takeException(), isNull);
  return h;
}

Future<void> _action(WidgetTester t, bool confirm) =>
    _tap(t, find.byKey(Key(confirm ? 'b65-confirm' : 'b65-cancel')));
Future<void> _hour(WidgetTester t, int value) async {
  await _tap(t, find.byKey(const Key('b65-hour-control')));
  final target = find.byKey(Key('b65-label-$value'));
  expect(t.getSize(target).width, greaterThanOrEqualTo(48));
  expect(t.getSize(target).height, greaterThanOrEqualTo(48));
  await t.tapAt(t.getCenter(target));
  await t.pumpAndSettle();
  expect(_live(t).time.hour, value);
  await _tap(t, find.byKey(const Key('b65-hour-control')));
}

Future<Map<int, Set<int>>> _masks(WidgetTester t, double scale) async {
  final d = t.view.devicePixelRatio, w = t.view.physicalSize.width.round();
  final result = <int, Set<int>>{};
  for (var hour = 0; hour < 24; hour++) {
    final f = find.byKey(Key('b65-label-$hour'));
    final text = t.widget<Text>(
      find.descendant(of: f, matching: find.byType(Text)),
    );
    final c = t.element(f),
        position = t.getTopLeft(
          find.descendant(of: f, matching: find.byType(Text)),
        );
    final painter = TextPainter(
      text: TextSpan(text: text.data, style: text.style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(c),
    )..layout();
    expect(text.style!.fontSize, 17);
    expect(painter.textScaler.scale(17), 17 * scale);
    final ox = (position.dx * d).floor() - 4,
        oy = (position.dy * d).floor() - 4;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(d)
      ..translate(-ox / d, -oy / d);
    painter.paint(canvas, position);
    final picture = recorder.endRecording();
    final img = await picture.toImage(
      (painter.width * d).ceil() + 10,
      (painter.height * d).ceil() + 10,
    );
    picture.dispose();
    painter.dispose();
    final rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final mask = <int>{};
    for (var y = 0; y < img.height; y++) {
      for (var x = 0; x < img.width; x++) {
        if (rgba!.getUint8((y * img.width + x) * 4 + 3) > 16) {
          mask.add((oy + y) * w + ox + x);
        }
      }
    }
    img.dispose();
    result[hour] = mask;
  }
  for (var a = 0; a < 24; a++) {
    for (var b = a + 1; b < 24; b++) {
      expect(
        result[a]!.intersection(result[b]!),
        isEmpty,
        reason: 'actual alpha>16 labels $a/$b intersect',
      );
    }
  }
  return result;
}

Future<Map<String, Object?>> _decorationEvidence(
  WidgetTester t,
  Map<int, Set<int>> masks,
) async {
  final p =
      t
              .widget<CustomPaint>(
                find.descendant(of: _dial, matching: find.byType(CustomPaint)),
              )
              .painter!
          as ReminderDialDecoration;
  final rect = t.getRect(_dial),
      d = t.view.devicePixelRatio,
      w = t.view.physicalSize.width.round();
  final ox = (rect.left * d).floor() - 4, oy = (rect.top * d).floor() - 4;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(d)
    ..translate(rect.left - ox / d, rect.top - oy / d);
  // Transparent face isolates the ACTUAL live decoration geometry/color. The
  // neutral fill is the only removed paint; no replacement text is measured.
  ReminderDialDecoration(
    geometry: p.geometry,
    value: p.value,
    hours: p.hours,
    face: Colors.transparent,
    accent: p.accent,
    marker: p.marker,
  ).paint(canvas, rect.size);
  final picture = recorder.endRecording();
  final img = await picture.toImage(
    (rect.width * d).ceil() + 10,
    (rect.height * d).ceil() + 10,
  );
  picture.dispose();
  final rgba = await img.toByteData(format: ui.ImageByteFormat.rawRgba),
      decor = <int>{};
  for (var y = 0; y < img.height; y++) {
    for (var x = 0; x < img.width; x++) {
      if (rgba!.getUint8((y * img.width + x) * 4 + 3) > 16) {
        decor.add((oy + y) * w + ox + x);
      }
    }
  }
  img.dispose();
  var overlap = 0;
  for (final mask in masks.values) {
    overlap += mask.intersection(decor).length;
  }
  expect(p.marker, isNotNull);
  final marker = (rect.topLeft + p.marker!) * d;
  final markerBox = Rect.fromCenter(
    center: marker,
    width: 12 * d,
    height: 4 * d,
  );
  final markerPixels = decor
      .where((v) => markerBox.contains(Offset(v % w + .5, v ~/ w + .5)))
      .toList();
  expect(markerPixels, isNotEmpty);
  final ink = masks.values.expand((m) => m).toSet();
  final offsets = <Offset>[
    for (var dx = -32; dx <= 32; dx++)
      for (var dy = -32; dy <= 32; dy++)
        if (dx * dx + dy * dy <= 32 * 32) Offset(dx.toDouble(), dy.toDouble()),
  ]..sort((a, b) => a.distanceSquared.compareTo(b.distanceSquared));
  double nearestTo(Set<int> values) {
    for (final delta in offsets) {
      final translation = delta.dy.toInt() * w + delta.dx.toInt();
      for (final pixel in markerPixels) {
        if (values.contains(pixel + translation)) return delta.distance;
      }
    }
    return double.infinity;
  }

  final nearest = nearestTo(ink), own = nearestTo(masks[p.value]!);
  final others = nearestTo(
    masks.entries.where((e) => e.key != p.value).expand((e) => e.value).toSet(),
  );

  return {
    'overlap': overlap,
    'markerPx': [marker.dx, marker.dy],
    'nearestMarkerInkPx': nearest,
    'markerToSelectedInkPx': own,
    'markerToOtherInkPx': others.isFinite ? others : null,
    if (!others.isFinite) 'otherInkDistanceLowerBoundPx': 32,
  };
}

Future<void> _record(
  WidgetTester t,
  String name,
  Map<String, Object?> data, {
  bool image = false,
}) async {
  if (_output.isEmpty) return;
  await t.runAsync(() async {
    final dir = Directory(_output);
    await dir.create(recursive: true);
    await File('${dir.path}/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    if (image) {
      final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(_frame),
      );
      final img = await boundary.toImage(pixelRatio: t.view.devicePixelRatio);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      await File('${dir.path}/$name.png')
          .writeAsBytes(png!.buffer.asUint8List());
    }
  });
}

void _stored(ReminderAppHarness h, int minute) {
  final row = decodeReminderDocument(h.store.raw).document.reminders.single;
  expect(row.id, _id);
  expect(row.minuteOfDay, minute);
  expect(row.weekdays.toSet(), <int>{3, 5});
  expect(row.enabled, isTrue);
  expect(h.scheduler.requestCount, 0);
  expect(h.scheduler.openSettingsCount, 0);
}

void _shippingCell(
  String lang,
  bool device24,
  bool narrow,
  bool dark,
  double scale,
) {
  final cell =
      'b65s_${lang}_device${device24 ? 24 : 12}_scale${scale}_${narrow ? 'narrow' : 'capture'}_${dark ? 'dark' : 'light'}';
  testWidgets(
    '$cell all painted selections, pointer/semantic hours, cancel Back input save',
    (t) async {
      final h = await _route(
        t,
        lang,
        device24,
        scale,
        narrow: narrow,
        dark: dark,
      );
      final writes = h.store.writeCount,
          schedules = h.scheduler.scheduleCount,
          cancels = h.scheduler.cancelCount;
      final masks = (await t.runAsync(() => _masks(t, scale)))!;
      final c = t.element(_dial), theme = Theme.of(c);
      final high = math.max(
        theme.colorScheme.primary.computeLuminance(),
        _live(t).face.computeLuminance(),
      );
      final low = math.min(
        theme.colorScheme.primary.computeLuminance(),
        _live(t).face.computeLuminance(),
      );
      final contrast = (high + .05) / (low + .05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      final overlaps = <int>[];
      final indicators = <Map<String, Object?>>[];
      for (var hour = 0; hour < 24; hour++) {
        await _hour(t, hour);
        final evidence = (await t.runAsync(
          () => _decorationEvidence(t, masks),
        ))!;
        final overlap = evidence['overlap'] as int;
        expect(
          evidence['nearestMarkerInkPx'] as double,
          greaterThanOrEqualTo(3),
        );
        expect(
          evidence['markerToSelectedInkPx'] as double,
          inInclusiveRange(3, 5 * t.view.devicePixelRatio),
        );
        indicators.add(evidence);
        overlaps.add(overlap);
        expect(
          overlap,
          0,
          reason: 'selection decoration crosses actual numeral ink for $hour',
        );
        if (<int>[8, 10, 20, 22].contains(hour)) {
          await _record(t, '${cell}_selected$hour', {
            'selected': hour,
            ...evidence,
            'decorativeInkOverlap': overlap,
            'contrast': contrast,
          }, image: true);
        }
      }
      final a = indicators[10]['markerPx']! as List<double>,
          b = indicators[22]['markerPx']! as List<double>;
      expect(
        (Offset(a[0], a[1]) - Offset(b[0], b[1])).distance,
        greaterThan(30 * t.view.devicePixelRatio),
        reason: 'same-angle rings need distinct non-color markers',
      );
      final handle = t.ensureSemantics();
      for (var hour = 0; hour < 24; hour++) {
        await _tap(t, find.byKey(const Key('b65-hour-control')));
        final f = find.byKey(Key('b65-label-$hour')), node = t.getSemantics(f);
        expect(
          node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
          isTrue,
        );
        node.owner!.performAction(node.id, ui.SemanticsAction.tap);
        await t.pumpAndSettle();
        expect(_live(t).time.hour, hour);
        await _tap(t, find.byKey(const Key('b65-hour-control')));
        expect(
          t
              .getSemantics(find.byKey(Key('b65-label-$hour')))
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          ui.Tristate.isTrue,
        );
      }
      handle.dispose();
      expect(h.store.writeCount, writes);
      await _action(t, false);
      _stored(h, 21 * 60);
      expect(h.store.writeCount, writes);
      expect(h.scheduler.scheduleCount, schedules);
      expect(h.scheduler.cancelCount, cancels);
      await _open(t);
      await _hour(t, 20);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      _stored(h, 21 * 60);
      expect(h.store.writeCount, writes);
      await _open(t);
      await _hour(t, 20);
      await _tap(t, find.byKey(const Key('b65-minute-control')));
      final rect = t.getRect(_dial), g = ReminderDialGeometry(t.getSize(_dial));
      if (narrow && !dark && (lang == 'en' || !device24)) {
        for (var minute = 0; minute < 60; minute++) {
          await t.tapAt(rect.topLeft + g.point(minute, hours: false));
          await t.pumpAndSettle();
          expect(_live(t).time.minute, minute);
        }
        final gesture = await t.startGesture(
          rect.topLeft + g.point(37, hours: false),
        );
        await gesture.moveTo(rect.topLeft + g.point(49, hours: false));
        await t.pumpAndSettle();
        await gesture.up();
        await t.pumpAndSettle();
        expect(_live(t).time.minute, 49);
      }
      await t.tapAt(rect.topLeft + g.point(37, hours: false));
      await t.pumpAndSettle();
      expect(_live(t).time.minute, 37);
      if (narrow && !dark && (lang == 'en' || !device24)) {
        await _record(t, '${cell}_minute37', {'minute': 37}, image: true);
      }
      await _tap(t, find.byKey(const Key('b65-entry-toggle')));
      await t.enterText(find.byKey(const Key('b65-input-hour')), '25');
      await _action(t, true);
      expect(find.byType(LargeTextReminderPicker), findsOneWidget);
      expect(h.store.writeCount, writes);
      if (narrow && !dark && (lang == 'en' || !device24)) {
        await _record(t, '${cell}_invalid_input', {
          'invalidHour': 25,
          'writes': 0,
        }, image: true);
      }
      await t.enterText(
        find.byKey(const Key('b65-input-hour')),
        lang == 'ar' ? '٢٠' : '20',
      );
      await t.enterText(
        find.byKey(const Key('b65-input-minute')),
        lang == 'ar' ? '٣٧' : '37',
      );
      await _tap(t, find.byKey(const Key('b65-entry-toggle')));
      expect(_live(t).time, const TimeOfDay(hour: 20, minute: 37));
      await _action(t, true);
      _stored(h, 20 * 60 + 37);
      expect(h.store.writeCount, writes + 1);
      await _open(t);
      expect(_live(t).time, const TimeOfDay(hour: 20, minute: 37));
      await _action(t, false);
      await _record(t, cell, {
        'locale': lang,
        'device24': device24,
        'narrow': narrow,
        'dark': dark,
        'scale': scale,
        'effectiveFontSize': 17 * scale,
        'all276Alpha16PairsClear': true,
        'all24DecorationOverlaps': overlaps,
        'all24Indicators': indicators,
        'selectedContrast': contrast,
        'pointerHours': 24,
        'semanticHours': 24,
        'writes': 1,
      });
      expect(t.takeException(), isNull);
    },
  );
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final lang in <String>['ar', 'en']) {
    for (final narrow in <bool>[false, true]) {
      for (final dark in <bool>[false, true]) {
        testWidgets(
          'B65 default $lang normal text route narrow$narrow dark$dark',
          (t) async {
            await _route(
              t,
              lang,
              true,
              1,
              narrow: narrow,
              dark: dark,
              expectPrototype: false,
            );
          },
        );
        if (lang == 'en') {
          testWidgets('B65 default EN12 large native narrow$narrow dark$dark', (
            t,
          ) async {
            await _route(
              t,
              lang,
              false,
              2,
              narrow: narrow,
              dark: dark,
              expectPrototype: false,
            );
          });
        }
      }
    }
  }
  for (final lang in <String>['ar', 'en']) {
    for (final narrow in <bool>[false, true]) {
      for (final dark in <bool>[false, true]) {
        _shippingCell(lang, lang == 'en', narrow, dark, 1.6);
        for (final device24 in <bool>[false, true]) {
          if (lang == 'en' && !device24) continue;
          _shippingCell(lang, device24, narrow, dark, 2);
        }
      }
      _shippingCell(lang, lang == 'en', narrow, false, 1.65);
      for (final scale in <double>[1.5, 1.599]) {
        testWidgets(
          'B65 default native below boundary $lang narrow$narrow scale$scale',
          (t) async {
            await _route(
              t,
              lang,
              true,
              scale,
              narrow: narrow,
              expectPrototype: false,
            );
          },
        );
      }
    }
  }
  for (final lang in <String>['ar', 'en']) {
    testWidgets('B65 default $lang shared editor draft cancel abandon Save', (
      t,
    ) async {
      final h = await _route(t, lang, lang == 'en', 2, narrow: true);
      await _action(t, false);
      final writes = h.store.writeCount, schedules = h.scheduler.scheduleCount;
      final repeat = AppL10n.of(
        t.element(find.byKey(const Key('reminder-row-b64-existing'))),
      ).rp5bReminderRepeat;
      Future<void> edit() => _tap(t, find.text(repeat));
      Future<void> pick() =>
          _tap(t, find.byKey(const Key('reminder-editor-time')));
      Future<void> input(int hour, int minute, bool confirm) async {
        await pick();
        await _tap(t, find.byKey(const Key('b65-entry-toggle')));
        await t.enterText(find.byKey(const Key('b65-input-hour')), '$hour');
        await t.enterText(find.byKey(const Key('b65-input-minute')), '$minute');
        await _action(t, confirm);
      }

      await edit();
      await input(20, 30, true);
      await pick();
      expect(_live(t).time, const TimeOfDay(hour: 20, minute: 30));
      await _action(t, false);
      await input(19, 45, false);
      await pick();
      expect(_live(t).time, const TimeOfDay(hour: 20, minute: 30));
      await _action(t, false);
      _stored(h, 21 * 60);
      expect(h.store.writeCount, writes);
      expect(h.scheduler.scheduleCount, schedules);
      await _tap(t, find.byType(BackButton).last);
      _stored(h, 21 * 60);
      await edit();
      await pick();
      expect(_live(t).time, const TimeOfDay(hour: 21, minute: 0));
      await _action(t, false);
      await input(20, 30, true);
      await _tap(t, find.byKey(const Key('reminder-editor-save')));
      _stored(h, 20 * 60 + 30);
      expect(h.store.writeCount, writes + 1);
      expect(t.takeException(), isNull);
    });
  }
}
