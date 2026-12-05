import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/profile/application/device_profile.dart';
import '../models/catalog.dart';

/// The model shown in exercise and people media (RFC-0011 §C.5, D-061 Q-5):
/// the `male` or `female` variant of the 3D character. `neutral` media
/// (pictures without a person) are the fallback for both.
///
/// Stored on this device only (RFC-0001 §E). Until the user picks one in
/// Workout settings it follows the onboarding gender answer (device-only,
/// RFC-0007), otherwise `female` (modest wear, MEDIA_SPEC §4).
enum MediaModelChoice { female, male }

extension MediaModelChoiceVariant on MediaModelChoice {
  ModelVariant get variant => switch (this) {
    MediaModelChoice.female => ModelVariant.female,
    MediaModelChoice.male => ModelVariant.male,
  };
}

/// Where the explicit choice is kept. Overridden in tests.
abstract class MediaVariantStore {
  Future<MediaModelChoice?> read();
  Future<void> write(MediaModelChoice choice);
}

class SharedPreferencesMediaVariantStore implements MediaVariantStore {
  const SharedPreferencesMediaVariantStore();

  /// `azm.` keeps the key inside the account-deletion sweep.
  static const String key = 'azm.media_model_variant.v1';

  @override
  Future<MediaModelChoice?> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    for (final choice in MediaModelChoice.values) {
      if (choice.name == raw) return choice;
    }
    return null;
  }

  @override
  Future<void> write(MediaModelChoice choice) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, choice.name);
  }
}

/// The test double: same contract, no plugin.
class InMemoryMediaVariantStore implements MediaVariantStore {
  InMemoryMediaVariantStore([this.stored]);

  MediaModelChoice? stored;

  @override
  Future<MediaModelChoice?> read() async => stored;

  @override
  Future<void> write(MediaModelChoice choice) async => stored = choice;
}

final mediaVariantStoreProvider = Provider<MediaVariantStore>(
  (ref) => const SharedPreferencesMediaVariantStore(),
);

/// The default before a choice: the onboarding gender, else `female`.
MediaModelChoice defaultMediaModel(AzmGender? gender) => switch (gender) {
  AzmGender.male => MediaModelChoice.male,
  AzmGender.female || null => MediaModelChoice.female,
};

/// The explicit choice (null until the user picks one in Workout settings).
/// Read from the store on first use; a choice made before that read lands
/// wins over it.
class MediaModelChoiceController extends Notifier<MediaModelChoice?> {
  bool _chosen = false;

  @override
  MediaModelChoice? build() {
    unawaited(_restore());
    return null;
  }

  Future<void> _restore() async {
    try {
      final stored = await ref.read(mediaVariantStoreProvider).read();
      if (!_chosen && stored != null) state = stored;
    } on Object {
      // No stored choice: the default applies.
    }
  }

  Future<void> select(MediaModelChoice choice) async {
    _chosen = true;
    state = choice;
    try {
      await ref.read(mediaVariantStoreProvider).write(choice);
    } on Object {
      // The choice still applies to this run.
    }
  }
}

final mediaModelChoiceControllerProvider =
    NotifierProvider<MediaModelChoiceController, MediaModelChoice?>(
      MediaModelChoiceController.new,
    );

/// The model in effect: the explicit choice, else the onboarding gender,
/// else `female` (D-061 Q-5).
final mediaModelProvider = Provider<MediaModelChoice>((ref) {
  final chosen = ref.watch(mediaModelChoiceControllerProvider);
  if (chosen != null) return chosen;
  return defaultMediaModel(
    ref.watch(deviceProfileControllerProvider.select((p) => p.gender)),
  );
});

/// The viewer's variant for the resolver (`male` or `female`; `neutral` is
/// always the second choice).
final mediaModelVariantProvider = Provider<ModelVariant>(
  (ref) => ref.watch(mediaModelProvider).variant,
);
