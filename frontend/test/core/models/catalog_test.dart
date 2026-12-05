import 'package:azm_app/core/models/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// `ExerciseReleaseSummary.hasExternalLoad` (SF3-A3): whether the player
/// should offer a load (kg/lb) input for a set of this exercise.
void main() {
  ExerciseReleaseSummary release({
    List<ExerciseEquipment> equipment = const [],
  }) => ExerciseReleaseSummary(
    id: 'r1',
    exerciseId: 'e1',
    releaseNumber: 1,
    difficulty: ExerciseDifficulty.beginner,
    exercise: const SlugRef(slug: 'test-exercise'),
    equipment: equipment,
  );

  ExerciseEquipment equipment(String code, {bool required = true}) =>
      ExerciseEquipment(
        requirement: required
            ? EquipmentRequirement.required
            : EquipmentRequirement.optional,
        equipment: CodeRef(code: code),
      );

  test('no equipment is bodyweight', () {
    expect(release().hasExternalLoad, isFalse);
  });

  test('a mat, a pull-up bar, a band, a jump rope and a fixed surface are '
      'bodyweight, alone or together', () {
    expect(
      release(equipment: <ExerciseEquipment>[equipment('mat', required: false)])
          .hasExternalLoad,
      isFalse,
    );
    expect(
      release(
        equipment: <ExerciseEquipment>[
          equipment('pull_up_bar'),
          equipment('resistance_band'),
          equipment('jump_rope'),
          equipment('chair', required: false),
          equipment('bench', required: false),
        ],
      ).hasExternalLoad,
      isFalse,
    );
  });

  test('dumbbells or a kettlebell imply an external load', () {
    expect(
      release(equipment: <ExerciseEquipment>[equipment('dumbbells')])
          .hasExternalLoad,
      isTrue,
    );
    expect(
      release(equipment: <ExerciseEquipment>[equipment('kettlebell')])
          .hasExternalLoad,
      isTrue,
    );
  });

  test('a loaded piece of equipment alongside a no-load one still implies a '
      'load', () {
    expect(
      release(
        equipment: <ExerciseEquipment>[
          equipment('mat', required: false),
          equipment('dumbbells'),
        ],
      ).hasExternalLoad,
      isTrue,
    );
  });

  test('an equipment code this build does not recognise implies a load '
      'rather than silently hiding one', () {
    expect(
      release(equipment: <ExerciseEquipment>[equipment('ez_bar')])
          .hasExternalLoad,
      isTrue,
    );
  });
}
