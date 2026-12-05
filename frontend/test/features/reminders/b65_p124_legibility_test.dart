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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/golden_harness.dart';
import '../../support/reminder_app_harness.dart';
import '../../support/reminder_test_support.dart';

// B65 reuses B64's calibrated real-route setup and local fake providers.
// Original B64 evidence remains archived; explicit native fixtures retain the control.
// Optional exports are external diagnostic files, never golden baselines.
const _output = String.fromEnvironment('B65_OUTPUT');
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
  bool nativeControl = true,
}) async {
  t.view
    ..physicalSize = narrow ? const Size(1080, 2340) : const Size(1264, 2736)
    ..devicePixelRatio = narrow ? 3 : 2.975
    ..padding = const FakeViewPadding(top: 138, bottom: 66)
    ..viewPadding = const FakeViewPadding(top: 138, bottom: 66);
  addTearDown(t.view.reset);
  // Retain the genuine Material control; shipping behavior is tested separately.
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

// SDK-private inspection is diagnostic only. Store and pointer outcomes below
// are independent of raster measurements and do not certify readability.
TimeOfDay _selected(WidgetTester t) =>
    (t.widget(_part('_Dial')) as dynamic).selectedTime as TimeOfDay;

Future<void> _hour(WidgetTester t, int hour) async {
  await _tap(t, _part('_DialHourControl'));
  final p = _painter(t);
  final ring = (p.primaryLabels as List<dynamic>)
      .where((dynamic l) => l.inner == (hour >= 12))
      .toList();
  final index = ring.indexWhere((dynamic l) => l.value == hour);
  expect(index, greaterThanOrEqualTo(0));
  final rect = t.getRect(_dial);
  final radius = rect.shortestSide / 2 - 28 - (hour >= 12 ? 28 : 0);
  final theta = math.pi / 2 - 2 * math.pi * index / ring.length;
  await t.tapAt(
    rect.center + Offset(radius * math.cos(theta), -radius * math.sin(theta)),
  );
  await t.pumpAndSettle();
  expect(_selected(t).hour, hour);
  await _tap(t, _part('_DialHourControl'));
  expect(_painter(t).selectedValue, hour);
}

// Replay the live SDK TextPainters at exact fractional placement, trying only
// supported dialTextStyle tracking/base-size alternatives. The live scaler
// is preserved; base-size changes are explicitly unapproved decision options. This is an OFFSCREEN option model, not a shipped theme change.
Future<Map<String, Object?>> _ink(
  WidgetTester t,
  double tracking, {
  double fontSize = 17,
  int alphaThreshold = 128,
  bool includeGeometry = true,
}) async {
  final p = _painter(t), d = t.view.devicePixelRatio;
  final rect = t.getRect(_dial), width = t.view.physicalSize.width.round();
  final masks = <int, Set<int>>{}, bounds = <String, List<int>>{};
  for (final inner in <bool>[false, true]) {
    final ring = (p.primaryLabels as List<dynamic>)
        .where((dynamic l) => l.inner == inner)
        .toList();
    for (var i = 0; i < ring.length; i++) {
      final dynamic label = ring[i];
      final source = label.painter as TextPainter;
      final span = source.text as TextSpan;
      final painter = TextPainter(
        text: TextSpan(
          text: span.text,
          style: span.style!.copyWith(
            letterSpacing: tracking,
            fontSize: fontSize,
          ),
        ),
        textDirection: source.textDirection,
        textScaler: source.textScaler,
      )..layout();
      expect(painter.text!.style!.fontSize, fontSize);
      expect(painter.textScaler.scale(17), source.textScaler.scale(17));
      final radius = rect.shortestSide / 2 - 28 - (inner ? 28 : 0);
      final theta = math.pi / 2 - 2 * math.pi * i / ring.length;
      final center =
          rect.center +
          Offset(radius * math.cos(theta), -radius * math.sin(theta));
      final topLeft = center - Offset(painter.width / 2, painter.height / 2);
      final ox = (topLeft.dx * d).floor() - 4,
          oy = (topLeft.dy * d).floor() - 4;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(d)
        ..translate(-ox / d, -oy / d);
      painter.paint(canvas, topLeft);
      final picture = recorder.endRecording();
      final img = await picture.toImage(
        (painter.width * d).ceil() + 10,
        (painter.height * d).ceil() + 10,
      );
      picture.dispose();
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final mask = <int>{};
      var left = img.width, top = img.height, right = 0, bottom = 0;
      for (var y = 0; y < img.height; y++) {
        for (var x = 0; x < img.width; x++) {
          if (data!.getUint8((y * img.width + x) * 4 + 3) < alphaThreshold) {
            continue;
          }
          mask.add((oy + y) * width + ox + x);
          left = math.min(left, x);
          top = math.min(top, y);
          right = math.max(right, x + 1);
          bottom = math.max(bottom, y + 1);
        }
      }
      img.dispose();
      painter.dispose();
      masks[label.value as int] = mask;
      bounds['${label.value}'] = <int>[
        ox + left,
        oy + top,
        ox + right,
        oy + bottom,
      ];
    }
  }
  final collisions = <Map<String, Object?>>[];
  for (var a = 0; a < 24; a++) {
    for (var b = a + 1; b < 24; b++) {
      final shared = masks[a]!.intersection(masks[b]!).length;
      if (shared > 0) {
        collisions.add({
          'hours': [a, b],
          'sharedInkPixels': shared,
        });
      }
    }
  }
  final clearance = <Map<String, Object?>>[];
  for (final pair in <List<int>>[
    [7, 19],
    [8, 20],
    [9, 21],
    [10, 22],
  ]) {
    var minimum = double.infinity;
    // Only boundary pixels can attain the nearest distance.
    List<int> edge(Set<int> m) => m
        .where(
          (p) =>
              !m.contains(p - 1) ||
              !m.contains(p + 1) ||
              !m.contains(p - width) ||
              !m.contains(p + width),
        )
        .toList();
    final a = masks[pair[0]]!, b = masks[pair[1]]!;
    if (a.intersection(b).isNotEmpty) {
      minimum = 0;
    } else {
      for (final x in edge(a)) {
        for (final y in edge(b)) {
          final dx = x % width - y % width, dy = x ~/ width - y ~/ width;
          minimum = math.min(minimum, (dx * dx + dy * dy).toDouble());
        }
      }
    }
    clearance.add({
      'hours': pair,
      'minInkPixelCenterDistancePx': math.sqrt(minimum),
    });
  }
  return {
    'baseFontSize': fontSize,
    'tracking': tracking,
    'effectiveFontSize': MediaQuery.textScalerOf(t.element(_dial))
        .scale(fontSize),
    'alphaThresholdInclusive': alphaThreshold,
    'inkBoundsPx': bounds,
    'all276PairCollisions': collisions,
    if (includeGeometry && fontSize == 17 && tracking == 0)
      'fullSizeGeometry': _geometry(t, masks),
    'clearance': clearance,
  };
}

// Pixel-translation feasibility only: reuse existing alpha>=128 masks, so
// every glyph keeps its exact occupied pixel count and effective 34sp ink.
// No rerender, font reduction or app/SDK geometry mutation is involved.
List<Map<String, Object?>> _geometry(WidgetTester t, Map<int, Set<int>> masks) {
  final rect = t.getRect(_dial), d = t.view.devicePixelRatio;
  final width = t.view.physicalSize.width.round(), p = _painter(t);
  final angles = <int, double>{};
  for (final inner in <bool>[false, true]) {
    final ring = (p.primaryLabels as List<dynamic>)
        .where((dynamic l) => l.inner == inner)
        .toList();
    for (var i = 0; i < ring.length; i++) {
      final value = ring[i].value as int;
      final a = math.pi / 2 - 2 * math.pi * i / ring.length;
      angles[value] = a;
    }
  }
  if (_output.isNotEmpty) {
    final c = t.element(_dial);
    final stem =
        'b65_${Localizations.localeOf(c).languageCode}_${t.view.physicalSize.width.round()}';
    Directory(_output).createSync(recursive: true);
    File('$_output/${stem}_masks.json').writeAsStringSync(
      jsonEncode({
        'alphaThresholdInclusive': 128,
        'dpr': d,
        'frameWidth': width,
        'dialCenterPx': [rect.center.dx * d, rect.center.dy * d],
        'faceRadiusPx': rect.shortestSide / 2 * d,
        'dotRadiusDp': p.dotRadius,
        'outerRadiusDp': rect.shortestSide / 2 - 28,
        'innerRadiusDp': rect.shortestSide / 2 - 56,
        'angles': angles.map((k, v) => MapEntry('$k', v)),
        'masks': masks.map((k, v) => MapEntry('$k', v.toList()..sort())),
      }),
    );
  }
  final results = <Map<String, Object?>>[];
  for (final delta in <List<double>>[
    [0, -4],
    [0, -6],
    [0, -8],
    [0, -10],
    [3, -3],
    [4, -4],
  ]) {
    final moved = <int, Set<int>>{}, shifts = <String, List<int>>{};
    var minFaceMargin = double.infinity;
    for (var hour = 0; hour < 24; hour++) {
      final amount = hour < 12 ? delta[0] : delta[1], a = angles[hour]!;
      final dx = (amount * math.cos(a) * d).round(),
          dy = (-amount * math.sin(a) * d).round();
      shifts['$hour'] = [dx, dy];
      moved[hour] = masks[hour]!.map((v) => v + dy * width + dx).toSet();
      expect(moved[hour]!.length, masks[hour]!.length);
      for (final pixel in moved[hour]!) {
        final px = pixel % width + .5 - rect.center.dx * d;
        final py = pixel ~/ width + .5 - rect.center.dy * d;
        minFaceMargin = math.min(
          minFaceMargin,
          rect.shortestSide / 2 * d - math.sqrt(px * px + py * py),
        );
      }
    }
    final pairs = <Map<String, Object?>>[];
    for (var a = 0; a < 24; a++) {
      for (var b = a + 1; b < 24; b++) {
        final shared = moved[a]!.intersection(moved[b]!).length;
        if (shared > 0) {
          pairs.add({
            'hours': [a, b],
            'sharedInkPixels': shared,
          });
        }
      }
    }
    final clearance = <Map<String, Object?>>[];
    for (final pair in <List<int>>[
      [7, 19],
      [8, 20],
      [9, 21],
      [10, 22],
    ]) {
      var nearest = double.infinity;
      List<int> edge(Set<int> m) => m
          .where(
            (v) =>
                !m.contains(v - 1) ||
                !m.contains(v + 1) ||
                !m.contains(v - width) ||
                !m.contains(v + width),
          )
          .toList();
      if (moved[pair[0]]!.intersection(moved[pair[1]]!).isNotEmpty) {
        nearest = 0;
      } else {
        for (final a in edge(moved[pair[0]]!)) {
          for (final b in edge(moved[pair[1]]!)) {
            final dx = a % width - b % width, dy = a ~/ width - b ~/ width;
            nearest = math.min(nearest, (dx * dx + dy * dy).toDouble());
          }
        }
      }
      clearance.add({
        'hours': pair,
        'minInkPixelCenterDistancePx': math.sqrt(nearest),
      });
    }
    results.add({
      'outerDeltaDp': delta[0],
      'innerDeltaDp': delta[1],
      'effectiveFontSize': 34,
      'all276PairCollisions': pairs,
      'clearance': clearance,
      'minimumInkToFacePx': minFaceMargin,
      'pixelCountPreserved': true,
      'shiftsPx': shifts,
      'outerSelectionCircleToFacePx':
          (28 - delta[0] - (p.dotRadius as double)) * d,
      'innerAdjacentCenterDistanceDp':
          2 * (rect.shortestSide / 2 - 56 + delta[1]) * math.sin(math.pi / 12),
      'ringHitMidpointDeltaDp': (delta[0] + delta[1]) / 2,
    });
  }
  return results;
}

Future<void> _export(
  WidgetTester t,
  String name,
  Map<String, Object?> data,
) async {
  if (_output.isEmpty) return;
  await t.runAsync(() async {
    final dir = Directory(_output);
    await dir.create(recursive: true);
    await File('${dir.path}/$name.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  });
}

Future<void> _action(WidgetTester t, bool confirm) async {
  final l = MaterialLocalizations.of(t.element(_dial));
  await _tap(
    t,
    find.widgetWithText(
      TextButton,
      confirm ? l.okButtonLabel : l.cancelButtonLabel,
    ),
  );
  expect(find.byType(TimePickerDialog), findsNothing);
}

void _calibrationTests(List<double> scales) {
  for (final lang in <String>['ar', 'en']) {
    for (final narrow in <bool>[false, true]) {
      for (final scale in scales) {
        testWidgets('B65 native calibration $lang narrow$narrow scale$scale', (
          t,
        ) async {
          await _route(
            t,
            lang,
            true,
            scale,
            narrow: narrow,
            nativeControl: scale >= 1.6,
          );
          final ink = (await t.runAsync(
            () => _ink(t, 0, alphaThreshold: 17, includeGeometry: false),
          ))!;
          if (scale < 1.6) {
            expect(
              ink['all276PairCollisions'] as List,
              isEmpty,
              reason: 'native ink must remain clear immediately below the default cutoff',
            );
          }
          final data = <String, Object?>{
            'locale': lang,
            'narrow': narrow,
            'scale': scale,
            'nativeControlOverride': scale >= 1.6,
            'dpr': t.view.devicePixelRatio,
            'ink': ink,
          };
          await _export(
            t,
            'native_${lang}_${narrow ? '360' : '425'}_scale$scale',
            data,
          );
          debugPrint('B65_CALIBRATION ${jsonEncode(data)}');
          await _action(t, false);
          expect(t.takeException(), isNull);
        });
      }
    }
  }
}

void main() {
  setUpAll(loadAzmGoldenFonts);
  if (const bool.fromEnvironment('B65_CALIBRATION')) {
    _calibrationTests(<double>[1.5, 1.55, 1.599, 1.6]);
    return;
  }
  _calibrationTests(<double>[1.599]);
  for (final lang in <String>['ar', 'en']) {
    for (final scale in <double>[1, 2]) {
      for (final narrow in <bool>[false, true]) {
        for (final dark in <bool>[false, true]) {
          final cell =
              'b65_${lang}_text${(scale * 100).round()}_${narrow ? 'narrow' : 'capture'}_${dark ? 'dark' : 'light'}';
          testWidgets(
            '$cell all24 pointer and semantic reachability, local save',
            (t) async {
              final semantics = t.ensureSemantics();

              final h = await _route(
                t,
                lang,
                true,
                scale,
                narrow: narrow,
                dark: dark,
              );
              final writes = h.store.writeCount;
              final visited = <int>[];
              for (var hour = 0; hour < 24; hour++) {
                await _hour(t, hour);
                visited.add(_selected(t).hour);
              }
              expect(
                visited.toSet(),
                Set<int>.from(List<int>.generate(24, (i) => i)),
              );
              // Real semantics actions on native hour control, wrapping all24.
              final semanticHours = <int>[];
              for (var i = 0; i < 24; i++) {
                final node = t.getSemantics(_part('_DialHourControl'));
                expect(
                  node.getSemanticsData().hasAction(
                    ui.SemanticsAction.increase,
                  ),
                  isTrue,
                );
                node.owner!.performAction(node.id, ui.SemanticsAction.increase);
                await t.pumpAndSettle();
                semanticHours.add(_selected(t).hour);
              }
              expect(semanticHours.toSet(), visited.toSet());
              expect(h.store.writeCount, writes);
              await _action(t, true);
              final saved = decodeReminderDocument(h.store.raw)
                  .document
                  .reminders
                  .single;
              expect(saved.id, _id);
              expect(saved.minuteOfDay, 23 * 60);
              expect(saved.weekdays.toSet(), <int>{3, 5});
              expect(saved.enabled, isTrue);
              expect(h.store.writeCount, writes + 1);
              expect(h.scheduler.requestCount, 0);
              expect(h.scheduler.openSettingsCount, 0);
              await _open(t);
              expect(_selected(t).hour, 23);
              await _action(t, false);
              semantics.dispose();
              await _export(t, '${cell}_route', {
                'executor': Platform.operatingSystem,
                'cell': cell,
                'pointerHours': visited,
                'semanticIncreaseHours': semanticHours,
                'device24': true,
                'locale': lang,
                'scale': scale,
                'dark': dark,
                'physicalWidth': t.view.physicalSize.width,
                'dpr': t.view.devicePixelRatio,
                'savedMinute': saved.minuteOfDay,
                'sameSyntheticId': saved.id == _id,
                'weekdays': saved.weekdays.toList(),
                'enabled': saved.enabled,
                'writesAfterConfirm': h.store.writeCount - writes,
                'permissionRequests': h.scheduler.requestCount,
              });
              expect(t.takeException(), isNull);
            },
          );
          // Ink options need only 4 large-text light cells: theme does not alter
          // glyph geometry, and inherited B64 matrices already freeze the rest.
          if (scale == 2 && !dark) {
            testWidgets('$cell typography offscreen options', (t) async {
              await _route(
                t,
                lang,
                true,
                scale,
                narrow: narrow,
                nativeControl: scale >= 1.6,
              );
              final options = <Map<String, Object?>>[];
              for (final tracking in <double>[0, -1, -2]) {
                options.add((await t.runAsync(() => _ink(t, tracking)))!);
              }
              for (final size in <double>[15, 14]) {
                options.add(
                  (await t.runAsync(() => _ink(t, 0, fontSize: size)))!,
                );
              }
              final data = <String, Object?>{
                'executor': Platform.operatingSystem,
                'cell': cell,
                'modelOnly': true,
                'dpr': t.view.devicePixelRatio,
                'physicalWidth': t.view.physicalSize.width,
                'liveScaler':
                    MediaQuery.textScalerOf(t.element(_dial)).scale(17) / 17,
                'options': options,
              };
              debugPrint('B65 ${jsonEncode(data)}');
              await _export(t, cell, data);
              await _action(t, false);
              expect(t.takeException(), isNull);
            });
          }
        }
      }
    }
  }
}
