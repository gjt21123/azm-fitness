import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/features/profile/presentation/settings_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF5 (D-056 PAR1-Q5, p128): the language dialog is a modal radio list of
/// "System default", العربية and English; a tap applies it and closes.
void main() {
  Future<ProviderContainer> pumpOpener(
    WidgetTester tester, {
    Locale? chosen,
  }) async {
    final container = ProviderContainer(
      overrides: <Override>[
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    addTearDown(container.dispose);
    if (chosen != null) {
      container.read(localeControllerProvider.notifier).select(chosen);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: chosen ?? AzmLocales.english,
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showLanguageDialog(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('three radio rows; System default is chosen by default', (
    tester,
  ) async {
    final container = await pumpOpener(tester);
    expect(find.byKey(const Key('language-dialog')), findsOneWidget);
    expect(find.text('System default'), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.byType(RadioListTile<String>), findsNWidgets(3));
    final system = tester.widget<RadioListTile<String>>(
      find.byKey(const Key('language-option-system')),
    );
    expect(
      RadioGroup.maybeOf<String>(
        tester.element(find.byKey(const Key('language-option-system'))),
      )?.groupValue,
      system.value,
    );

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('language-dialog')), findsNothing);
    expect(container.read(localeControllerProvider), AzmLocales.arabic);
  });

  testWidgets('System default clears the choice', (tester) async {
    final container = await pumpOpener(tester, chosen: AzmLocales.arabic);
    expect(find.text('لغة النظام'), findsOneWidget);
    await tester.tap(find.text('لغة النظام'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('language-dialog')), findsNothing);
    expect(container.read(localeControllerProvider), isNull);
  });
}
