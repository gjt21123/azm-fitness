import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_config.dart';
import '../features/auth/application/session_controller.dart';
import '../features/workout/application/active_workout_controller.dart';
import 'app.dart';
import 'state/app_providers.dart';

/// Starts the app.
///
/// Mocks are the default, so a plain `flutter run` never touches a live
/// project. Supabase is initialised only when the build was given a URL and a
/// publishable key, for example with
/// `--dart-define-from-file=config/development.json`. Only the publishable
/// (anon) key is ever used; `service_role` and any other secret never exist
/// in this app.
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();

  if (config.backendMode == BackendMode.supabase) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
      // `detectSessionInUri: false` because the app owns the one deep-link
      // subscription (`app/router/auth_deep_link_listener.dart`) and hands
      // each link to `AzmBackend.handleAuthDeepLink`, which calls
      // `getSessionFromUrl` itself.
      //
      // Two independent `AppLinks().uriLinkStream` subscriptions do not both
      // receive warm intents: proven on an API 35 emulator on 2026-09-04,
      // where `supabase_flutter`'s own observer logged "handle deeplink uri"
      // for a link delivered through `onNewIntent` while the app's listener
      // received nothing, so the link established a session but never routed.
      // Cold starts worked; the warm path is the common one (the user is
      // sitting on "check your inbox" and switches to their mail app).
      //
      // PKCE is stated rather than inherited from the library default: the
      // deep-link handler accepts only its `?code=` form (S19-F12).
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  final container = ProviderContainer(
    overrides: <Override>[appConfigProvider.overrideWithValue(config)],
  );

  // Restore the session before the first frame decides a route. The
  // controller asks the backend: on Supabase that is the session
  // `Supabase.initialize` just restored from local storage, on mocks there is
  // none and the app opens signed out.
  await container.read(sessionControllerProvider.notifier).restore();

  // The theme the user chose is on the device, not in the process: without
  // this a relaunch fell back to `ThemeMode.system`, so a phone in dark mode
  // reopened the app dark while the settings switch read "off" (DEF-03).
  await container.read(themeModeControllerProvider.notifier).restore();

  // The language the user picked is on the device too (SR2, G-22): without
  // this every relaunch forgot it and followed the phone's language again.
  await container.read(localeControllerProvider.notifier).restore();

  // A workout killed mid-session comes back paused from the device store, so
  // the first redirect can already offer to resume it (ADR-0004). With no
  // session on the device the document is dropped instead (S19-F05).
  await container
      .read(activeWorkoutControllerProvider.notifier)
      .restore(hasSession: container.read(backendProvider).hasCurrentSession);

  runApp(
    UncontrolledProviderScope(container: container, child: const AzmApp()),
  );
}
