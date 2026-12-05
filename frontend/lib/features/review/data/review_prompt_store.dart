import 'package:shared_preferences/shared_preferences.dart';

/// Whether the D-034 store-review prompt has already been attempted on this
/// device. Reset only with app data (uninstall, "clear storage"), never by
/// the app itself.
abstract interface class ReviewPromptStore {
  Future<bool> hasAsked();

  Future<void> markAsked();
}

/// The device store, one versioned key like every other key the app owns.
class SharedPreferencesReviewPromptStore implements ReviewPromptStore {
  const SharedPreferencesReviewPromptStore();

  static const String key = 'azm.review_prompt_asked.v1';

  @override
  Future<bool> hasAsked() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key) ?? false;
  }

  @override
  Future<void> markAsked() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, true);
  }
}

/// The test double: same contract, no plugin.
class InMemoryReviewPromptStore implements ReviewPromptStore {
  InMemoryReviewPromptStore([this._asked = false]);

  bool _asked;

  bool get asked => _asked;

  @override
  Future<bool> hasAsked() async => _asked;

  @override
  Future<void> markAsked() async => _asked = true;
}
