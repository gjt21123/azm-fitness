import 'package:azm_app/features/review/application/review_prompt_controller.dart';
import 'package:azm_app/features/review/data/review_gate.dart';
import 'package:azm_app/features/review/data/review_prompt_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// D-034: the review trigger itself, behind [ReviewGate] and
/// [ReviewPromptStore] fakes — no plugin channel, no device.
void main() {
  late FakeReviewGate gate;
  late InMemoryReviewPromptStore store;
  late ProviderContainer container;

  ProviderContainer buildContainer() => ProviderContainer(
    overrides: <Override>[
      reviewGateProvider.overrideWithValue(gate),
      reviewPromptStoreProvider.overrideWithValue(store),
    ],
  );

  ReviewPromptController controller() =>
      container.read(reviewPromptControllerProvider.notifier);

  setUp(() {
    gate = FakeReviewGate();
    store = InMemoryReviewPromptStore();
    container = buildContainer();
  });
  tearDown(() => container.dispose());

  test('the first call asks and persists "already asked"', () async {
    await controller().maybeRequestReview();
    expect(gate.requestCount, 1);
    expect(await store.hasAsked(), isTrue);
  });

  test('a second call never asks again', () async {
    await controller().maybeRequestReview();
    await controller().maybeRequestReview();
    expect(gate.requestCount, 1);
  });

  test(
    'a device that already asked never asks again on a fresh controller',
    () async {
      container.dispose();
      store = InMemoryReviewPromptStore(true);
      container = buildContainer();
      await controller().maybeRequestReview();
      expect(gate.requestCount, 0);
    },
  );

  test('unavailable on this device still counts as the one attempt', () async {
    gate.available = false;
    await controller().maybeRequestReview();
    expect(gate.requestCount, 0);
    expect(await store.hasAsked(), isTrue);
  });

  test('a platform failure never throws and still persists', () async {
    gate.failure = Exception('boom');
    await expectLater(controller().maybeRequestReview(), completes);
    expect(await store.hasAsked(), isTrue);
  });
}
