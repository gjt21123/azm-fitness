import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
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
import 'support/b67_standard_arabic_prototype.dart';

// Current production control and explicitly isolated prototype. No activation
// define/provider changes production routing; no golden baseline is updated.
const _output = String.fromEnvironment('B67_OUTPUT');
const _frame = Key('b67-frame');
const _id = 'b67-existing';
Finder _part(String name) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == name);
Finder get _native =>
    find.descendant(of: _part('_Dial'), matching: find.byType(CustomPaint));
dynamic _paint(WidgetTester t) => t.widget<CustomPaint>(_native).painter;
Finder _key(String key) => find.byKey(Key('b67-$key'));
B67Dial _live(WidgetTester t) => t.widget<B67Dial>(find.byType(B67Dial));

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
Future<void> _record(
  WidgetTester t,
  String name, {
  required bool prototype,
}) async {
  if (_output.isEmpty) return;
  final d = t.view.devicePixelRatio;
  final dial = prototype ? _key('dial') : _native;
  final r = t.getRect(dial), c = t.element(dial);
  final labels = <Map<String, Object?>>[];
  if (prototype) {
    for (var hour = 0; hour < 24; hour++) {
      final target = _key('label-$hour');
      final f = find.descendant(of: target, matching: find.byType(Text));
      final text = t.widget<Text>(f);
      final data = t.getSemantics(target).getSemanticsData();
      labels.add({
        'value': hour,
        'text': text.data,
        'textRectPx': _rect(t.getRect(f), d),
        'targetRectPx': _rect(t.getRect(target), d),
        'semanticsLabel': data.label,
        'semanticsValue': data.value,
        'selected': data.flagsCollection.isSelected == ui.Tristate.isTrue,
        'tap': data.hasAction(ui.SemanticsAction.tap),
      });
    }
  } else {
    for (final dynamic label in (_paint(t).primaryLabels as List<dynamic>)) {
      final value = label.value as int;
      final p = label.painter as TextPainter;
      final center = _nativePoint(t, value);
      labels.add({
        'value': value,
        'text': p.text!.toPlainText(),
        'inner': label.inner,
        'textRectPx': _rect(
          Rect.fromCenter(center: center, width: p.width, height: p.height),
          d,
        ),
      });
    }
  }
  final data = <String, Object?>{
    'name': name,
    'executor': Platform.operatingSystem,
    'productionActivated': false,
    'entry': prototype
        ? 'explicit test-only showDialog after real-route Cancel; no persistence bridge'
        : 'real Settings/General/reminders/card-time production route',
    'physicalSize': [t.view.physicalSize.width, t.view.physicalSize.height],
    'dpr': d,
    'physicalInsets': [138, 66],
    'locale': Localizations.localeOf(c).toLanguageTag(),
    'direction': Directionality.of(c).name,
    'effective24': MediaQuery.alwaysUse24HourFormatOf(c),
    'textScale17': MediaQuery.textScalerOf(c).scale(17),
    'dialRectPx': _rect(r, d),
    'surfacePx': _rect(
      t.getRect(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first,
      ),
      d,
    ),
    'selectedHour': prototype ? _live(t).time.hour : _paint(t).selectedValue,
    'labels': labels,
  };
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: d);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = Directory(_output);
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    await File('${dir.path}/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  });
}

// Raster each actual Text widget at its live global fractional position.
// All276 pair intersections, separate from hand/underline and visual inspection.
Future<void> _glyphs(WidgetTester t) async {
  final masks = <Set<int>>[];
  final d = t.view.devicePixelRatio, width = t.view.physicalSize.width.round();
  for (var hour = 0; hour < 24; hour++) {
    final f = find.descendant(
      of: _key('label-$hour'),
      matching: find.byType(Text),
    );
    final text = t.widget<Text>(f), c = t.element(f);
    final pos = t.getTopLeft(f);
    final p = TextPainter(
      text: TextSpan(text: text.data, style: text.style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(c),
    )..layout();
    final x = (pos.dx * d).floor() - 2, y = (pos.dy * d).floor() - 2;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(d)
      ..translate(-x / d, -y / d);
    p.paint(canvas, pos);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (p.width * d).ceil() + 6,
      (p.height * d).ceil() + 6,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final mask = <int>{};
    for (var py = 0; py < image.height; py++) {
      for (var px = 0; px < image.width; px++) {
        if (bytes!.getUint8((py * image.width + px) * 4 + 3) > 16) {
          mask.add((y + py) * width + x + px);
        }
      }
    }
    picture.dispose();
    image.dispose();
    p.dispose();
    masks.add(mask);
  }
  for (var a = 0; a < 24; a++) {
    for (var b = a + 1; b < 24; b++) {
      expect(
        masks[a].intersection(masks[b]),
        isEmpty,
        reason: 'actual ink $a/$b',
      );
    }
  }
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
      for (final device24 in [false, true]) {
        testWidgets(
          'B67 production $cell device24=$device24 retains documented reversal and correct stores',
          (t) async {
            final semantics = t.ensureSemantics();
            try {
              final h = await _route(
                t,
                narrow: narrow,
                dark: dark,
                device24: device24,
              );
              var writes = h.store.writeCount;
              final labels = (_paint(t).primaryLabels as List<dynamic>);
              expect(
                labels.singleWhere((dynamic x) => x.value == 0).inner,
                isFalse,
              );
              expect(
                labels.singleWhere((dynamic x) => x.value == 12).inner,
                isTrue,
              );
              expect(_nativePoint(t, 0).dy, lessThan(_nativePoint(t, 12).dy));
              expect(_nativePoint(t, 9).dx, lessThan(_nativePoint(t, 21).dx));
              if (!device24) {
                await _record(t, 'native_${cell}_21', prototype: false);
              }
              for (final hour in [0, 12, 9, 21]) {
                await _nativeHour(t, hour);
                if (!device24 && (hour == 0 || hour == 12)) {
                  await _record(t, 'native_${cell}_$hour', prototype: false);
                }
                await _action(t, true);
                _stored(h, hour * 60, ++writes);
                await _open(t);
                expect(
                  t
                      .widget<TimePickerDialog>(find.byType(TimePickerDialog))
                      .initialTime,
                  TimeOfDay(hour: hour, minute: 0),
                );
              }
              await _nativeHour(t, 0);
              await _action(t, false);
              _stored(h, 1260, writes);
              await _open(t);
              await _nativeHour(t, 12);
              await t.binding.handlePopRoute();
              await t.pumpAndSettle();
              _stored(h, 1260, writes);
              expect(t.takeException(), isNull);
            } finally {
              semantics.dispose();
            }
          },
        );
      }
      testWidgets(
        'B67 isolated prototype $cell positions, all pointer/semantic hours, minutes and return values',
        (t) async {
          final semantics = t.ensureSemantics();
          try {
            final h = await _route(t, narrow: narrow, dark: dark);
            final writes = h.store.writeCount,
                schedules = h.scheduler.scheduleCount;
            await _action(t, false);
            Future<TimeOfDay?> launch(TimeOfDay initial) {
              final c = t.element(
                find.byKey(const Key('reminder-time-b67-existing')),
              );
              // Deliberate test-only launch, NOT the application's picker callback.
              return showB67Prototype(c, initial);
            }

            var result = launch(const TimeOfDay(hour: 21, minute: 0));
            await t.pumpAndSettle();
            final dial = _key('dial'),
                c = t.element(dial),
                center = t.getRect(dial).center;
            expect(Directionality.of(c), TextDirection.rtl);
            expect(MediaQuery.textScalerOf(c).scale(17), 17);
            final headerText = t
                .widgetList<Text>(
                  find.descendant(
                    of: _key('hour-control'),
                    matching: find.byType(Text),
                  ),
                )
                .last;
            expect(
              headerText.style!.fontSize,
              Theme.of(c).textTheme.displayLarge!.fontSize,
            );
            expect(headerText.style!.fontSize, 56);
            // Arabic device12 ambient is false; production pickReminderMinute is
            // responsible for forcing24. The prototype entry must explicitly do so.
            expect(MediaQuery.alwaysUse24HourFormatOf(c), isTrue);
            final inner = t.getCenter(_key('label-0')),
                outer = t.getCenter(_key('label-12'));
            expect(inner.dx, closeTo(center.dx, .001));
            expect(outer.dx, closeTo(center.dx, .001));
            expect(outer.dy, lessThan(inner.dy));
            expect(inner.dy, lessThan(center.dy));
            expect((inner - center).distance, closeTo(72, .001));
            expect((outer - center).distance, closeTo(100, .001));
            expect(
              t.getCenter(_key('label-9')).dx,
              lessThan(t.getCenter(_key('label-21')).dx),
            );
            await _record(t, 'prototype_${cell}_21', prototype: true);
            await t.runAsync(() => _glyphs(t));
            final theme = Theme.of(c), face = _live(t).face;
            expect(
              _contrast(theme.colorScheme.primary, face),
              greaterThanOrEqualTo(4.5),
            );
            expect(
              _contrast(theme.colorScheme.onSurface, face),
              greaterThanOrEqualTo(4.5),
            );
            for (var hour = 0; hour < 24; hour++) {
              await _tap(t, _key('hour-control'));
              // Independent geometric expectation, not point()/valueAt() output.
              final angle = hour % 12 * math.pi / 6 - math.pi / 2;
              final radius = (hour == 0 || (hour >= 13)) ? 72.0 : 100.0;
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
              final node = t
                  .getSemantics(_key('label-$hour'))
                  .getSemanticsData();
              final l = MaterialLocalizations.of(c);
              expect(node.label, l.timePickerHourLabel);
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
              if (hour == 0 || hour == 12) {
                await _record(t, 'prototype_${cell}_$hour', prototype: true);
              }
              await semanticsTap(t, _key('label-${(hour + 1) % 24}'));
              expect(_live(t).time.hour, (hour + 1) % 24);
            }
            for (var minute = 0; minute < 60; minute++) {
              await _tap(t, _key('minute-control'));
              final angle = minute * math.pi / 30 - math.pi / 2;
              await t.tapAt(
                center + Offset(math.cos(angle), math.sin(angle)) * 100,
              );
              await t.pumpAndSettle();
              expect(_live(t).time.minute, minute);
            }
            await _action(t, false);
            expect(await result, isNull);
            for (final hour in [0, 12, 9, 21]) {
              result = launch(const TimeOfDay(hour: 20, minute: 0));
              await t.pumpAndSettle();
              await semanticsTap(t, _key('label-$hour'));
              await _action(t, true);
              expect(await result, TimeOfDay(hour: hour, minute: 0));
            }
            result = launch(const TimeOfDay(hour: 21, minute: 0));
            await t.pumpAndSettle();
            await _tap(t, _key('entry-toggle'));
            expect(
              t.widget<TextField>(find.byType(TextField).first).style!.fontSize,
              44,
            );
            await t.enterText(_key('input-hour'), '٢٤');
            await _action(t, true);
            expect(find.byType(B67Picker), findsOneWidget);
            await t.enterText(_key('input-hour'), '٠٠');
            await t.enterText(_key('input-minute'), '٣٧');
            await _tap(t, _key('entry-toggle'));
            expect(_live(t).time, const TimeOfDay(hour: 0, minute: 37));
            await _action(t, true);
            expect(await result, const TimeOfDay(hour: 0, minute: 37));
            result = launch(const TimeOfDay(hour: 12, minute: 0));
            await t.pumpAndSettle();
            await t.binding.handlePopRoute();
            await t.pumpAndSettle();
            expect(await result, isNull);
            _stored(h, 1260, writes);
            expect(h.scheduler.scheduleCount, schedules);
            expect(t.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }
  for (final dark in [false, true]) {
    testWidgets(
      'B67 production shared editor dark=$dark draft Cancel abandon and explicit save',
      (t) async {
        final h = await _route(t, narrow: true, dark: dark);
        await _action(t, false);
        final writes = h.store.writeCount;
        final repeat = AppL10n.of(
          t.element(find.byKey(const Key('reminder-row-b67-existing'))),
        ).rp5bReminderRepeat;
        Future<void> editor() => _tap(t, find.text(repeat));
        Future<void> picker() =>
            _tap(t, find.byKey(const Key('reminder-editor-time')));
        await editor();
        await picker();
        await _nativeHour(t, 0);
        await _action(t, true);
        _stored(h, 1260, writes);
        await picker();
        expect(
          t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
          const TimeOfDay(hour: 0, minute: 0),
        );
        await _nativeHour(t, 12);
        await _action(t, false);
        await picker();
        expect(
          t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
          const TimeOfDay(hour: 0, minute: 0),
        );
        await _action(t, false);
        await _tap(t, find.byType(BackButton).last);
        _stored(h, 1260, writes);
        await editor();
        await picker();
        expect(
          t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
          const TimeOfDay(hour: 21, minute: 0),
        );
        await _nativeHour(t, 12);
        await _action(t, true);
        await _tap(t, find.byKey(const Key('reminder-editor-save')));
        _stored(h, 720, writes + 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
