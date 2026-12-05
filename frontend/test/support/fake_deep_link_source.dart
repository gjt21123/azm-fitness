import 'dart:async';

import 'package:azm_app/core/deeplinks/deep_link_source.dart';

/// A [DeepLinkSource] a test drives by hand, standing in for the OS.
class FakeDeepLinkSource implements DeepLinkSource {
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();

  @override
  Stream<Uri> get uriStream => _controller.stream;

  /// Delivers [uri] as if the OS had opened the app with it.
  void emit(Uri uri) => _controller.add(uri);

  void dispose() => unawaited(_controller.close());
}
