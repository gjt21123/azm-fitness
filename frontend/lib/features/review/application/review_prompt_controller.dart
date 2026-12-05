import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/review_gate.dart';
import '../data/review_prompt_store.dart';

/// Where [ReviewPromptStore] comes from. Overridden in tests.
final reviewPromptStoreProvider = Provider<ReviewPromptStore>(
  (ref) => const SharedPreferencesReviewPromptStore(),
);

/// Where [ReviewGate] comes from. Overridden in tests.
final reviewGateProvider = Provider<ReviewGate>(
  (ref) => const InAppReviewGate(),
);

/// D-034: ask for a store review once, after the user's first confirmed
/// **completed** workout, never during a workout and never gated on
/// sentiment. The state is "has this device already asked" (or asked this
/// run, before the persisted write lands) so a second qualifying summary —
/// this run or a future one — is always a no-op.
class ReviewPromptController extends Notifier<bool> {
  bool _restored = false;

  @override
  bool build() {
    unawaited(_restore());
    return false;
  }

  ReviewPromptStore get _store => ref.read(reviewPromptStoreProvider);

  ReviewGate get _gate => ref.read(reviewGateProvider);

  Future<void> _restore() async {
    try {
      final asked = await _store.hasAsked();
      if (asked) state = true;
    } on Object {
      // Treat an unreadable store as "not asked yet"; worst case this
      // device asks again, which the OS's own quota still governs.
    } finally {
      _restored = true;
    }
  }

  /// Called from the workout summary once it shows a confirmed `complete`
  /// result. Idempotent and never throws: a platform failure here must
  /// never break the summary screen around it.
  Future<void> maybeRequestReview() async {
    if (state) return;
    if (!_restored) await _restore();
    if (state) return;
    // Mark first: "ask once" is about the attempt, not about the OS
    // actually choosing to display something (its quota is its own
    // business, per the Play/App Store guidance this session recorded).
    state = true;
    try {
      await _store.markAsked();
    } on Object {
      // Best-effort; the in-memory flag still holds for this run.
    }
    try {
      if (await _gate.isAvailable()) {
        await _gate.requestReview();
      }
    } on Object {
      // A failed platform call must never surface to the summary screen.
    }
  }
}

final reviewPromptControllerProvider =
    NotifierProvider<ReviewPromptController, bool>(ReviewPromptController.new);
