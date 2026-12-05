import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// DR9 (PAR2 X10): goldens draw real shadows.
///
/// `flutter_test`'s default binding sets `debugDisableShadows`, so an elevated
/// card, sheet or button rendered as a hard black hairline and the goldens
/// misstated how the app looks on a phone. This config applies to the files
/// in `test/golden/` only (the nearest `flutter_test_config.dart` wins), so
/// the rest of the suite keeps the default binding, like the font loading in
/// `test/support/golden_harness.dart`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AzmGoldenBinding();
  await testMain();
}

/// The automated test binding with shadows painted. Created before any test
/// calls `TestWidgetsFlutterBinding.ensureInitialized`, which then keeps it.
class AzmGoldenBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get disableShadows => false;
}
