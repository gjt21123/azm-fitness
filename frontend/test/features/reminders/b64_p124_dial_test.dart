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

// External diagnostic evidence only; never updates a golden baseline.
const _output = String.fromEnvironment('B64_OUTPUT');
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
}) async {
  t.view
    ..physicalSize = narrow ? const Size(1080, 2340) : const Size(1264, 2736)
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  // Retain the genuine Material control; shipping behavior is tested separately.
  final h = ReminderAppHarness(
    nativeDialControl: true,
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

List<double> _rect(Rect r, double d) => <double>[
  r.left * d,
  r.top * d,
  r.right * d,
  r.bottom * d,
];
// Rasterize each live TextPainter at its actual global subpixel placement.
// Only metadata is retained; no replacement font, label or picker is painted
// into the app. Pixel-center clearance is not a subjective readability pass.
Future<Map<String, Object?>> _glyphEvidence(
  WidgetTester t,
  dynamic painter,
) async {
  final d = t.view.devicePixelRatio;
  final dial = t.getRect(_dial);
  final frameWidth = t.view.physicalSize.width.round();
  final masks = <int, Set<int>>{};
  final bounds = <String, List<int>>{};
  for (final inner in <bool>[false, true]) {
    final ring = (painter.primaryLabels as List<dynamic>)
        .where((dynamic l) => l.inner == inner)
        .toList();
    for (var i = 0; i < ring.length; i++) {
      final dynamic label = ring[i];
      final text = label.painter as TextPainter;
      final radius = dial.shortestSide / 2 - 28 - (inner ? 28 : 0);
      final theta = math.pi / 2 - 2 * math.pi * i / ring.length;
      final center =
          dial.center +
          Offset(radius * math.cos(theta), -radius * math.sin(theta));
      final topLeft = center - Offset(text.width / 2, text.height / 2);
      final originX = (topLeft.dx * d).floor() - 4;
      final originY = (topLeft.dy * d).floor() - 4;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(d)
        ..translate(-originX / d, -originY / d);
      text.paint(canvas, topLeft);
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        (text.width * d).ceil() + 10,
        (text.height * d).ceil() + 10,
      );
      picture.dispose();
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final mask = <int>{};
      var left = image.width, top = image.height, right = 0, bottom = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = 0; x < image.width; x++) {
          if (rgba!.getUint8((y * image.width + x) * 4 + 3) <= 16) continue;
          mask.add((originY + y) * frameWidth + originX + x);
          left = math.min(left, x);
          top = math.min(top, y);
          right = math.max(right, x + 1);
          bottom = math.max(bottom, y + 1);
        }
      }
      image.dispose();
      masks[label.value as int] = mask;
      bounds['${label.value}'] = <int>[
        originX + left,
        originY + top,
        originX + right,
        originY + bottom,
      ];
    }
  }
  List<int> edge(Set<int> mask) => mask
      .where(
        (p) =>
            !mask.contains(p - 1) ||
            !mask.contains(p + 1) ||
            !mask.contains(p - frameWidth) ||
            !mask.contains(p + frameWidth),
      )
      .toList();
  final pairs = <Map<String, Object?>>[];
  for (final values in <List<int>>[
    <int>[9, 21],
    <int>[8, 20],
    <int>[7, 19],
    <int>[10, 22],
  ]) {
    final a = masks[values[0]], b = masks[values[1]];
    if (a == null || b == null) continue;
    final overlap = a.intersection(b).length;
    var minSquared = double.infinity;
    if (overlap > 0) {
      minSquared = 0;
    } else {
      for (final p in edge(a)) {
        for (final q in edge(b)) {
          final dx = p % frameWidth - q % frameWidth;
          final dy = p ~/ frameWidth - q ~/ frameWidth;
          minSquared = math.min(minSquared, (dx * dx + dy * dy).toDouble());
        }
      }
    }
    pairs.add(<String, Object?>{
      'hours': values,
      'sharedInkPixels': overlap,
      'minInkPixelCenterDistancePx': math.sqrt(minSquared),
    });
  }
  return <String, Object?>{
    'alphaThreshold': 16,
    'inkBoundsPx': bounds,
    'adjacentPairs': pairs,
  };
}

Future<void> _record(WidgetTester t, String name) async {
  final c = t.element(_dial);
  final d = t.view.devicePixelRatio;
  final dynamic p = _painter(t);
  final l = MaterialLocalizations.of(c);
  final labels = <Map<String, Object?>>[];
  for (final dynamic label in p.primaryLabels as List<dynamic>) {
    final TextPainter text = label.painter as TextPainter;
    labels.add(<String, Object?>{
      'text': text.text!.toPlainText(),
      'inner': label.inner,
      'value': label.value,
      'font': text.text!.style?.fontFamily,
    });
  }
  final data = <String, Object?>{
    'cell': name,
    'executor': Platform.operatingSystem,
    'physicalSize': <double>[
      t.view.physicalSize.width,
      t.view.physicalSize.height,
    ],
    'dpr': d,
    'viewPaddingPx': <double>[
      t.view.viewPadding.top,
      t.view.viewPadding.bottom,
    ],
    'pickerMediaPaddingDp': <double>[
      MediaQuery.paddingOf(c).top,
      MediaQuery.paddingOf(c).bottom,
    ],
    'locale': Localizations.localeOf(c).toLanguageTag(),
    'direction': Directionality.of(c).name,
    'textScale': MediaQuery.textScalerOf(c).scale(10) / 10,
    'effective24': MediaQuery.alwaysUse24HourFormatOf(c),
    'safeRouteBoundsPx': _rect(t.getRect(find.byType(Dialog)), d),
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
    'paintedFaceDiameterPx': t.getRect(_dial).shortestSide * d,
    'hourControlPx': _rect(t.getRect(_part('_DialHourControl')), d),
    'minuteControlPx': _rect(t.getRect(_part('_DialMinuteControl')), d),
    'headerPx': _rect(t.getRect(_part('_DialTimePickerHeader')), d),
    'dialPx': _rect(t.getRect(_dial), d),
    'cancelPx': _rect(
      t.getRect(find.widgetWithText(TextButton, l.cancelButtonLabel)),
      d,
    ),
    'confirmPx': _rect(
      t.getRect(find.widgetWithText(TextButton, l.okButtonLabel)),
      d,
    ),
    'dialBackground': (p.backgroundColor as Color).toARGB32().toRadixString(16),
    'handColor': (p.handColor as Color).toARGB32().toRadixString(16),
    'selectedValue': p.selectedValue,
    'selectionRadius': p.radius,
    'selectionTheta': p.theta,
    'labels': labels,
    if (_output.isNotEmpty && name.endsWith('_hour'))
      'glyphRaster': await t.runAsync(() => _glyphEvidence(t, p)),
    'headerTexts': t
        .widgetList<Text>(
          find.descendant(
            of: _part('_DialTimePickerHeader'),
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data)
        .toList(),
  };
  debugPrint('B64 ${jsonEncode(data)}');
  if (_output.isEmpty) return;
  final b = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  await t.runAsync(() async {
    final img = await b.toImage(pixelRatio: d);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final dir = Directory(_output);
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    await File('${dir.path}/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  });
}

Future<void> _action(WidgetTester t, {required bool confirm}) async {
  final l = MaterialLocalizations.of(t.element(_dial));
  final action = find.widgetWithText(
    TextButton,
    confirm ? l.okButtonLabel : l.cancelButtonLabel,
  );
  expect(t.getSize(action).width, greaterThanOrEqualTo(48));
  expect(t.getSize(action).height, greaterThanOrEqualTo(48));
  await _tap(t, action);
  expect(find.byType(TimePickerDialog), findsNothing);
}

Future<void> _change(WidgetTester t, bool twentyFour) async {
  final r = t.getRect(_dial);
  final radius = r.shortestSide / 2 - 28;
  final target = twentyFour ? radius - 28 : radius;
  // Actual pointer input: 20 (8 PM), then auto-advanced minute ring at 30.
  await t.tapAt(r.center + Offset(-math.sqrt(3) / 2 * target, target / 2));
  await t.pumpAndSettle();
  await t.tapAt(t.getRect(_dial).center + Offset(0, radius));
  await t.pumpAndSettle();
  expect(_painter(t).selectedValue, 30);
}

void _stored(ReminderAppHarness h, int minute) {
  final rows = decodeReminderDocument(h.store.raw).document.reminders;
  expect(rows, hasLength(1));
  expect(rows.single.id, _id);
  expect(rows.single.minuteOfDay, minute);
  expect(rows.single.weekdays.toSet(), <int>{3, 5});
  expect(rows.single.enabled, isTrue);
  expect(h.scheduler.requestCount, 0);
  expect(h.scheduler.openSettingsCount, 0);
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final lang in <String>['ar', 'en']) {
    for (final device24 in <bool>[false, true]) {
      for (final scale in <double>[1, 2]) {
        for (final narrow in <bool>[false, true]) {
          final cell =
              'b64_${lang}_device${device24 ? 24 : 12}_text${(scale * 100).round()}_${narrow ? 'narrow' : 'capture'}';
          testWidgets('$cell route, dial, cancel/back, confirm and reopen', (
            t,
          ) async {
            final h = await _route(t, lang, device24, scale, narrow: narrow);
            final twentyFour = device24 || lang == 'ar';
            expect(_painter(t).selectedValue, twentyFour ? 21 : 9);
            final writes = h.store.writeCount,
                schedules = h.scheduler.scheduleCount,
                cancels = h.scheduler.cancelCount;
            await _record(t, '${cell}_hour');
            await _change(t, twentyFour);
            await _record(t, '${cell}_minute');
            await _action(t, confirm: false);
            _stored(h, 21 * 60);
            expect(h.store.writeCount, writes);
            expect(h.scheduler.scheduleCount, schedules);
            expect(h.scheduler.cancelCount, cancels);
            await _open(t);
            await _change(t, twentyFour);
            await t.binding.handlePopRoute();
            await t.pumpAndSettle();
            expect(find.byType(TimePickerDialog), findsNothing);
            expect(h.store.writeCount, writes);
            _stored(h, 21 * 60);
            await _open(t);
            await _change(t, twentyFour);
            await _action(t, confirm: true);
            _stored(h, 20 * 60 + 30);
            expect(h.store.writeCount, writes + 1);
            expect(h.scheduler.scheduleCount, greaterThan(schedules));
            await _open(t);
            expect(
              t
                  .widget<TimePickerDialog>(find.byType(TimePickerDialog))
                  .initialTime,
              const TimeOfDay(hour: 20, minute: 30),
            );
            await _tap(t, find.byIcon(Icons.keyboard_outlined));
            expect(find.byType(TextField), findsNWidgets(2));
            await _tap(t, find.byIcon(Icons.access_time));
            expect(_painter(t).selectedValue, twentyFour ? 20 : 8);
            await _action(t, confirm: false);
            expect(t.takeException(), isNull);
          });
        }
      }
    }
    for (final scale in <double>[1, 2]) {
      for (final narrow in <bool>[false, true]) {
        testWidgets(
          'B64 $lang dark text$scale narrow$narrow preserves defaults and selection',
          (t) async {
            final h = await _route(
              t,
              lang,
              false,
              scale,
              narrow: narrow,
              dark: true,
            );
            final cell =
                'b64_${lang}_device12_text${(scale * 100).round()}_${narrow ? 'narrow' : 'capture'}_dark_hour';
            await _record(t, cell);
            await _change(t, lang == 'ar');
            await _action(t, confirm: true);
            _stored(h, 20 * 60 + 30);
            expect(t.takeException(), isNull);
          },
        );
      }
    }
    testWidgets('B64 $lang shared editor draft, cancel, abandon and Save', (
      t,
    ) async {
      final h = await _route(t, lang, false, 2);
      await _action(t, confirm: false);
      final writes = h.store.writeCount, schedules = h.scheduler.scheduleCount;
      final repeat = AppL10n.of(
        t.element(find.byKey(const Key('reminder-row-b64-existing'))),
      ).rp5bReminderRepeat;
      Future<void> edit() => _tap(t, find.text(repeat));
      Future<void> pick() =>
          _tap(t, find.byKey(const Key('reminder-editor-time')));
      Future<void> input(int hour, int minute, {required bool confirm}) async {
        await pick();
        await _tap(t, find.byIcon(Icons.keyboard_outlined));
        expect(find.byType(TextField), findsNWidgets(2));
        await t.enterText(find.byType(TextField).at(0), '$hour');
        await t.enterText(find.byType(TextField).at(1), '$minute');
        final l = MaterialLocalizations.of(
          t.element(find.byType(TimePickerDialog)),
        );
        await _tap(
          t,
          find.widgetWithText(
            TextButton,
            confirm ? l.okButtonLabel : l.cancelButtonLabel,
          ),
        );
      }

      await edit();
      await input(lang == 'ar' ? 20 : 8, 30, confirm: true);
      await pick();
      expect(
        t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
        const TimeOfDay(hour: 20, minute: 30),
      );
      await _action(t, confirm: false);
      await input(lang == 'ar' ? 19 : 7, 45, confirm: false);
      await pick();
      expect(
        t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
        const TimeOfDay(hour: 20, minute: 30),
      );
      await _action(t, confirm: false);
      _stored(h, 21 * 60);
      expect(h.store.writeCount, writes);
      expect(h.scheduler.scheduleCount, schedules);
      await _tap(t, find.byType(BackButton).last);
      _stored(h, 21 * 60);
      await edit();
      await pick();
      expect(
        t.widget<TimePickerDialog>(find.byType(TimePickerDialog)).initialTime,
        const TimeOfDay(hour: 21, minute: 0),
      );
      await _action(t, confirm: false);
      await input(lang == 'ar' ? 20 : 8, 30, confirm: true);
      await _tap(t, find.byKey(const Key('reminder-editor-save')));
      _stored(h, 20 * 60 + 30);
      expect(h.store.writeCount, writes + 1);
      expect(t.takeException(), isNull);
    });
  }
}
