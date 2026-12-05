import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'l10n/app_localizations.dart';
import 'router/app_router.dart';
import 'state/app_providers.dart';
import 'theme/azm_theme.dart';

/// The application widget.
///
/// Text direction is never set by hand anywhere in the app: `MaterialApp`
/// derives it from the active locale, so choosing `ar` puts the whole tree in
/// RTL and `en` in LTR.
class AzmApp extends ConsumerStatefulWidget {
  const AzmApp({super.key});

  @override
  ConsumerState<AzmApp> createState() => _AzmAppState();
}

class _AzmAppState extends ConsumerState<AzmApp> {
  @override
  void initState() {
    super.initState();
    // The emailed confirmation and reset links arrive as OS deep links; this
    // is what turns them into a route (`auth_deep_link_listener.dart`).
    ref.read(authDeepLinkListenerProvider).start();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeModeControllerProvider);

    return MaterialApp.router(
      onGenerateTitle: (context) => AppL10n.of(context).appTitle,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      theme: AzmTheme.light(),
      darkTheme: AzmTheme.dark(),
      themeMode: themeMode,
      // D-031: Tajawal for Arabic, Inter for English, chosen from the locale
      // `MaterialApp` resolved (the user's choice or the device's).
      builder: (context, child) => AzmScriptTheme(child: child!),
      locale: locale,
      supportedLocales: AzmLocales.supported,
      localeResolutionCallback: (deviceLocale, supported) =>
          AzmLocales.resolve(locale ?? deviceLocale, supported),
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        AppL10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
