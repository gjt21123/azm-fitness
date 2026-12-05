/// `goals` and `equipment` reference rows (data access contract v1).
///
/// Hand-written rather than `json_serializable`: both shapes are two fields
/// wide and stable (`AGENTS.md` asks for lightweight layering, not codegen for
/// its own sake). `code` never changes meaning once shipped
/// (`docs/architecture/DATA_MODEL.md`, S04-D18); `name` is the embedded
/// translation row for the active locale.
library;

class Goal {
  const Goal({required this.id, required this.code, required this.name});

  factory Goal.fromJson(Map<String, dynamic> json) {
    return Goal(
      id: json['id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
    );
  }

  final String id;
  final String code;
  final String name;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'code': code,
    'name': name,
  };
}

class EquipmentOption {
  const EquipmentOption({
    required this.id,
    required this.code,
    required this.name,
  });

  factory EquipmentOption.fromJson(Map<String, dynamic> json) {
    return EquipmentOption(
      id: json['id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
    );
  }

  final String id;
  final String code;
  final String name;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'code': code,
    'name': name,
  };
}

/// A `muscle_groups` reference row. Same two-field shape as the others; it
/// exists so the catalog's muscle filter offers and labels every active group
/// from the server instead of from the codes that happen to be on the current
/// page (`data-access.v1.md` 1.0.3, "Filters").
class MuscleGroupOption {
  const MuscleGroupOption({
    required this.id,
    required this.code,
    required this.name,
  });

  factory MuscleGroupOption.fromJson(Map<String, dynamic> json) {
    return MuscleGroupOption(
      id: json['id'] as String,
      code: json['code'] as String,
      name: json['name'] as String,
    );
  }

  final String id;
  final String code;
  final String name;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'code': code,
    'name': name,
  };
}
