import 'package:in_app_review/in_app_review.dart';

/// The platform's official store-review prompt (D-034): Google Play's
/// In-App Review API on Android, `SKStoreReviewController.requestReview`
/// on iOS. Whether a dialog actually appears is the OS's decision (its own
/// time-bound quota); this app only ever asks once, never gates on
/// sentiment, and never draws a custom star screen first.
abstract interface class ReviewGate {
  /// Whether the device can show the prompt at all (Play Store/App Store
  /// present, OS version supported). `false` is not an error.
  Future<bool> isAvailable();

  /// Asks the OS to show the prompt if it judges this the right moment.
  Future<void> requestReview();
}

/// The production gate: a thin wrapper so no other file imports the plugin.
class InAppReviewGate implements ReviewGate {
  const InAppReviewGate();

  @override
  Future<bool> isAvailable() => InAppReview.instance.isAvailable();

  @override
  Future<void> requestReview() => InAppReview.instance.requestReview();
}

/// The test double: records calls, never touches a plugin channel.
class FakeReviewGate implements ReviewGate {
  FakeReviewGate({this.available = true, this.failure});

  bool available;
  Object? failure;
  int requestCount = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> requestReview() async {
    requestCount++;
    final toThrow = failure;
    if (toThrow != null) throw toThrow;
  }
}
