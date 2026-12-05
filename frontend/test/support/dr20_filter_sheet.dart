import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/workout/domain/exercise_replacement.dart';
import 'package:azm_app/features/workout/presentation/replace_exercise_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'rx1_catalog.dart';
import 'workout_test_harness.dart';

/// Isolated p028 fixture, so unrelated p026/p027 overflow cannot mask p028.
Future<void> pumpDr20Filter(
  WidgetTester tester,
  WorkoutHarness h,
  Locale locale, {
  bool large = false,
}) async {
  tester.view.physicalSize = large
      ? const Size(960, 1704)
      : const Size(1275, 2760);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  h.container.read(localeControllerProvider.notifier).select(locale);
  final rows = Rx1Catalog.rows(arabic: locale.languageCode == 'ar');
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AzmTheme.light(),
        locale: locale,
        supportedLocales: AzmLocales.supported,
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(large ? 2 : 1)),
          child: AzmScriptTheme(child: child!),
        ),
        home: Scaffold(
          body: ReplaceFilterSheet(
            current: rows.first,
            catalog: rows,
            initial: const ReplaceFilter(
              area: ReplaceArea.shoulders,
              difficulty: ExerciseDifficulty.beginner,
              equipment: noEquipmentFilter,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
