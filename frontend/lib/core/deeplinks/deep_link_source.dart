import 'dart:async';

import 'package:app_links/app_links.dart';

/// Where incoming OS deep links come from.
///
/// The interface exists so the app's own routing listener can be driven in a
/// widget test without a platform channel; the production implementation is a
/// thin wrapper over `app_links`, the same package `supabase_flutter` uses
/// internally for its session detection.
abstract interface class DeepLinkSource {
  /// Every link the OS hands the app, including the one that launched it.
  Stream<Uri> get uriStream;
}

/// The real source. `AppLinks.uriLinkStream` already replays the launch link
/// on Android and iOS, so there is no separate initial-link call to make.
class AppLinksDeepLinkSource implements DeepLinkSource {
  AppLinksDeepLinkSource({AppLinks? appLinks})
    : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  @override
  Stream<Uri> get uriStream => _appLinks.uriLinkStream;
}

/// A source that never emits.
///
/// Used on mock builds and in tests: only a real project sends the emails that
/// produce these links, and constructing the platform plugin in a unit test
/// would fail on the missing channel.
class InertDeepLinkSource implements DeepLinkSource {
  const InertDeepLinkSource();

  @override
  Stream<Uri> get uriStream => const Stream<Uri>.empty();
}
