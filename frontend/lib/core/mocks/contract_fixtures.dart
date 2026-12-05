/// Response payloads copied verbatim from the accepted backend contracts.
///
/// They are kept as raw JSON so a reviewer can diff them line by line against
/// the contract files, and so the mocks decode exactly what PostgREST would
/// return. The shapes were proven end to end against the development project
/// in S06 (handoff `S06-supabase-baseline-apply.md`, criterion BC-06).
///
/// Sources:
/// - `contracts/backend/data-access.v1.md`, "Fixtures"
/// - `contracts/backend/rpc-program-enrollment.v1.md`
/// - `contracts/backend/rpc-workout-runtime.v1.md`
///
/// The S05 gap that two fixture ids were not parseable UUIDs is closed:
/// `data-access.v1.md` 1.0.2 and `rpc-workout-runtime.v1.md` 1.0.1 replaced
/// the `w…`/`i…` prefixes with `b…`/`c…`, and S12 carried the change here. Ids
/// are still typed as opaque `String` throughout the client, which is a
/// deliberate choice and not a workaround.
library;

import 'dart:convert';

class ContractFixtures {
  const ContractFixtures._();

  /// `data-access.v1.md` — published exercise release item (Arabic embed).
  static const String exerciseReleaseArabicJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "سكوات بوزن الجسم", "summary": "تمرين أساسي للجزء السفلي"}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}]
}''';

  /// The same release with the English embed, so the catalog mock can answer
  /// both locales. Ids are unchanged; only the translation row differs.
  static const String exerciseReleaseEnglishJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "Bodyweight squat", "summary": "A foundational lower-body movement"}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}]
}''';

  /// A second catalog row so list, search and pagination states have something
  /// to work with. Same shape as the contract fixture.
  static const String secondExerciseReleaseArabicJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "push-up"},
  "translations": [{"name": "تمرين الضغط", "summary": "تمرين أساسي للجزء العلوي"}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}]
}''';

  static const String secondExerciseReleaseEnglishJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "push-up"},
  "translations": [{"name": "Push-up", "summary": "A foundational upper-body movement"}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}]
}''';

  /// `data-access.v1.md` 1.0.3 — the first release as the **detail** query
  /// returns it: the same row plus `instruction_steps`, `coaching_cues` and
  /// the alternatives embed, each alternative named with its published
  /// release since 1.2.3 (SF2c). The list fixtures above deliberately omit those
  /// three, because the list query does not select them.
  static const String exerciseReleaseDetailArabicJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "سكوات بوزن الجسم", "summary": "تمرين أساسي للجزء السفلي", "instruction_steps": ["قف وقدماك بعرض الكتفين.", "انزل بالحوض للخلف والأسفل.", "ادفع بالكعبين للعودة إلى الوقوف."], "coaching_cues": ["أبقِ الصدر مرفوعاً"]}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": [{"sort_order": 1, "alternative_exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11", "alternative": {"slug": "push-up", "releases": [{"id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11", "release_number": 1, "difficulty": "beginner", "hold": false, "exercise": {"slug": "push-up"}, "translations": [{"name": "تمرين الضغط", "summary": "تمرين أساسي للجزء العلوي", "instruction_steps": ["ابدأ بوضع اللوح على راحتيك.", "انزل بصدرك نحو الأرض.", "ادفع للعودة إلى وضع البداية."], "coaching_cues": []}], "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}], "equipment": [], "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}]}]}}]
}''';

  /// The English detail row for the same release.
  static const String exerciseReleaseDetailEnglishJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "Bodyweight squat", "summary": "A foundational lower-body movement", "instruction_steps": ["Stand with your feet shoulder-width apart.", "Sit your hips back and down.", "Drive through your heels to stand up."], "coaching_cues": ["Keep your chest up"]}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": [{"sort_order": 1, "alternative_exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11", "alternative": {"slug": "push-up", "releases": [{"id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11", "release_number": 1, "difficulty": "beginner", "hold": false, "exercise": {"slug": "push-up"}, "translations": [{"name": "Push-up", "summary": "A foundational upper-body movement", "instruction_steps": ["Start in a plank on your palms.", "Lower your chest towards the floor.", "Press back to the start."], "coaching_cues": []}], "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}], "equipment": [], "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}]}]}}]
}''';

  /// The second release as the detail query returns it. It carries no
  /// coaching cues, which is the difference between "the read returned an
  /// empty list" and "the read never selected the field".
  static const String secondExerciseReleaseDetailArabicJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "push-up"},
  "translations": [{"name": "تمرين الضغط", "summary": "تمرين أساسي للجزء العلوي", "instruction_steps": ["ابدأ بوضع اللوح على راحتيك.", "انزل بصدرك نحو الأرض.", "ادفع للعودة إلى وضع البداية."], "coaching_cues": []}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": []
}''';

  /// The English detail row for the second release.
  static const String secondExerciseReleaseDetailEnglishJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e11",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "push-up"},
  "translations": [{"name": "Push-up", "summary": "A foundational upper-body movement", "instruction_steps": ["Start in a plank on your palms.", "Lower your chest towards the floor.", "Press back to the start."], "coaching_cues": []}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "chest"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_push_up", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": []
}''';

  /// `data-access.v1.md` — `muscle_groups`, active and ordered by
  /// `sort_order`, with the active locale's translation flattened the way
  /// `SupabaseBackend` flattens it. Codes, ids and order match the S06
  /// reference data on the development project.
  static const String muscleGroupsArabicJson = '''
[
  {"id": "30000000-0000-4000-8000-000000000001", "code": "chest", "name": "الصدر"},
  {"id": "30000000-0000-4000-8000-000000000002", "code": "back", "name": "الظهر"},
  {"id": "30000000-0000-4000-8000-000000000003", "code": "shoulders", "name": "الكتفان"},
  {"id": "30000000-0000-4000-8000-000000000004", "code": "biceps", "name": "العضلة ذات الرأسين"},
  {"id": "30000000-0000-4000-8000-000000000005", "code": "triceps", "name": "العضلة ثلاثية الرؤوس"},
  {"id": "30000000-0000-4000-8000-000000000006", "code": "core", "name": "الجذع"},
  {"id": "30000000-0000-4000-8000-000000000007", "code": "glutes", "name": "المؤخرة"},
  {"id": "30000000-0000-4000-8000-000000000008", "code": "quadriceps", "name": "الفخذ الأمامي"},
  {"id": "30000000-0000-4000-8000-000000000009", "code": "hamstrings", "name": "الفخذ الخلفي"},
  {"id": "30000000-0000-4000-8000-000000000010", "code": "calves", "name": "السمانة"},
  {"id": "30000000-0000-4000-8000-000000000011", "code": "full_body", "name": "الجسم كاملاً"}
]''';

  static const String muscleGroupsEnglishJson = '''
[
  {"id": "30000000-0000-4000-8000-000000000001", "code": "chest", "name": "Chest"},
  {"id": "30000000-0000-4000-8000-000000000002", "code": "back", "name": "Back"},
  {"id": "30000000-0000-4000-8000-000000000003", "code": "shoulders", "name": "Shoulders"},
  {"id": "30000000-0000-4000-8000-000000000004", "code": "biceps", "name": "Biceps"},
  {"id": "30000000-0000-4000-8000-000000000005", "code": "triceps", "name": "Triceps"},
  {"id": "30000000-0000-4000-8000-000000000006", "code": "core", "name": "Core"},
  {"id": "30000000-0000-4000-8000-000000000007", "code": "glutes", "name": "Glutes"},
  {"id": "30000000-0000-4000-8000-000000000008", "code": "quadriceps", "name": "Quadriceps"},
  {"id": "30000000-0000-4000-8000-000000000009", "code": "hamstrings", "name": "Hamstrings"},
  {"id": "30000000-0000-4000-8000-000000000010", "code": "calves", "name": "Calves"},
  {"id": "30000000-0000-4000-8000-000000000011", "code": "full_body", "name": "Full body"}
]''';

  /// `data-access.v1.md` — active enrollment with schedule (English embed),
  /// plus the release's `status` column, which the client select reads since
  /// S15 so a release retired after enrollment (S14-D06) can be announced.
  /// It is a column of the same `program_releases` embed the contract
  /// example already reads; the contract's fixture predates it.
  static const String activeEnrollmentJson = '''
{
  "id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "status": "active",
  "started_on": "2026-09-02",
  "release": {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
    "status": "published",
    "duration_weeks": 1,
    "sessions_per_week": 2,
    "difficulty": "beginner",
    "translations": [{"title": "Home Start", "description": "Two short sessions to build the habit."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000001"},
      {"id": "d1000000-0000-4000-8000-000000000002", "week_number": 1, "day_number": 4, "workout_release_id": "b1000000-0000-4000-8000-000000000002"}
    ]
  }
}''';

  /// The same enrollment with the Arabic program translation.
  static const String activeEnrollmentArabicJson = '''
{
  "id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "status": "active",
  "started_on": "2026-09-02",
  "release": {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
    "status": "published",
    "duration_weeks": 1,
    "sessions_per_week": 2,
    "difficulty": "beginner",
    "translations": [{"title": "بداية من المنزل", "description": "حصتان قصيرتان لبناء العادة."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000001"},
      {"id": "d1000000-0000-4000-8000-000000000002", "week_number": 1, "day_number": 4, "workout_release_id": "b1000000-0000-4000-8000-000000000002"}
    ]
  }
}''';

  /// `data-access.v1.md` — profile row after onboarding.
  static const String profileJson = '''
{
  "user_id": "a1b2c3d4-0000-4000-8000-000000000001",
  "display_name": "Sara",
  "locale": "ar",
  "timezone": "Asia/Riyadh",
  "unit_system": "metric",
  "fitness_level": "beginner",
  "training_days_per_week": 3,
  "preferred_session_duration_seconds": 1800,
  "onboarding_completed_at": "2026-09-02T18:30:00Z",
  "created_at": "2026-09-02T18:25:10Z",
  "updated_at": "2026-09-02T18:30:00Z"
}''';

  /// `rpc-program-enrollment.v1.md` — `enroll_in_program` response.
  static const String enrollInProgramJson = '''
{
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "client_enrollment_id": "3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10",
  "program_release_id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
  "status": "active",
  "started_on": "2026-09-02",
  "created": true
}''';

  /// `rpc-program-enrollment.v1.md` — `leave_program` response.
  static const String leaveProgramJson = '''
{
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "status": "abandoned",
  "abandoned_at": "2026-09-10T17:02:11Z",
  "already_abandoned": false
}''';

  /// `rpc-workout-runtime.v1.md` — `start_workout` response.
  static const String startWorkoutJson = '''
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "client_session_id": "7d6c5b4a-0000-4000-8000-000000000012",
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "program_day_id": "d1000000-0000-4000-8000-000000000001",
  "workout_release_id": "b1000000-0000-4000-8000-000000000001",
  "status": "active",
  "started_at": "2026-09-02T18:40:00Z",
  "created": true,
  "exercises": [
    {
      "session_exercise_id": "f1000000-0000-4000-8000-000000000021",
      "sort_order": 1,
      "workout_item_id": "c1000000-0000-4000-8000-000000000031",
      "prescribed_exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
      "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
      "substitution_reason": null,
      "prescription": {
        "snapshot_version": 1,
        "block": {"sort_order": 1, "kind": "warmup", "rounds": 1, "rest_between_rounds_seconds": 0},
        "item": {"sort_order": 1, "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      }
    }
  ]
}''';

  /// `rpc-workout-runtime.v1.md` — `record_set_logs` response.
  static const String recordSetLogsJson = '''
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "results": [
    {"client_set_id": "8a000000-0000-4000-8000-000000000041", "set_log_id": "9b000000-0000-4000-8000-000000000051", "outcome": "created"},
    {"client_set_id": "8a000000-0000-4000-8000-000000000042", "set_log_id": "9b000000-0000-4000-8000-000000000052", "outcome": "unchanged"}
  ]
}''';

  /// `rpc-workout-runtime.v1.md` — `complete_workout` response.
  static const String completeWorkoutJson = '''
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "client_session_id": "7d6c5b4a-0000-4000-8000-000000000012",
  "status": "completed",
  "started_at": "2026-09-02T18:40:00Z",
  "finished_at": "2026-09-02T19:12:30Z",
  "finished_local_date": "2026-09-02",
  "active_duration_seconds": 1710,
  "already_completed": false,
  "totals": {"completed_sets": 9, "skipped_sets": 1, "total_reps": 96, "total_volume_kg": 0, "total_duration_seconds": 60},
  "enrollment": {"enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d", "status": "active", "completed_at": null}
}''';

  /// `rpc-workout-runtime.v1.md` — `abandon_workout` response.
  static const String abandonWorkoutJson = '''
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "status": "abandoned",
  "finished_at": "2026-09-02T18:52:00Z",
  "already_abandoned": false
}''';

  /// `rpc-program-enrollment.v1.md` — failure body (HTTP 409). Kept so the
  /// error mapper is exercised against the exact PostgREST envelope.
  static const String enrollmentActiveExistsErrorJson = '''
{
  "code": "PT409",
  "message": "ENROLLMENT_ACTIVE_EXISTS",
  "details": "{\\"active_enrollment_id\\":\\"b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d\\",\\"active_client_enrollment_id\\":\\"3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10\\"}",
  "hint": null
}''';

  /// `goals`, translated (data access contract v1, "Readable resources").
  /// Codes are the initial set frozen by `docs/architecture/DATA_MODEL.md`;
  /// the contract itself gives no fixture for this table, so ids are
  /// synthetic and owned by this session.
  static const String goalsArabicJson = '''
[
  {"id": "c0a10000-0000-4000-8000-000000000001", "code": "fat_loss", "name": "خسارة الوزن"},
  {"id": "c0a10000-0000-4000-8000-000000000002", "code": "muscle_gain", "name": "بناء العضلات"},
  {"id": "c0a10000-0000-4000-8000-000000000003", "code": "general_fitness", "name": "لياقة عامة"},
  {"id": "c0a10000-0000-4000-8000-000000000004", "code": "endurance", "name": "التحمل"}
]''';

  static const String goalsEnglishJson = '''
[
  {"id": "c0a10000-0000-4000-8000-000000000001", "code": "fat_loss", "name": "Fat loss"},
  {"id": "c0a10000-0000-4000-8000-000000000002", "code": "muscle_gain", "name": "Muscle gain"},
  {"id": "c0a10000-0000-4000-8000-000000000003", "code": "general_fitness", "name": "General fitness"},
  {"id": "c0a10000-0000-4000-8000-000000000004", "code": "endurance", "name": "Endurance"}
]''';

  /// `equipment`, translated. Same status as [goalsArabicJson].
  static const String equipmentArabicJson = '''
[
  {"id": "c0e10000-0000-4000-8000-000000000001", "code": "mat", "name": "سجادة تمرين"},
  {"id": "c0e10000-0000-4000-8000-000000000002", "code": "dumbbells", "name": "دمبل"},
  {"id": "c0e10000-0000-4000-8000-000000000003", "code": "resistance_band", "name": "شريط مقاومة"},
  {"id": "c0e10000-0000-4000-8000-000000000004", "code": "kettlebell", "name": "كيتل بيل"},
  {"id": "c0e10000-0000-4000-8000-000000000005", "code": "pull_up_bar", "name": "عقلة"},
  {"id": "c0e10000-0000-4000-8000-000000000006", "code": "bench", "name": "مقعد تمرين"},
  {"id": "c0e10000-0000-4000-8000-000000000007", "code": "jump_rope", "name": "حبل قفز"},
  {"id": "c0e10000-0000-4000-8000-000000000008", "code": "chair", "name": "كرسي"}
]''';

  static const String equipmentEnglishJson = '''
[
  {"id": "c0e10000-0000-4000-8000-000000000001", "code": "mat", "name": "Mat"},
  {"id": "c0e10000-0000-4000-8000-000000000002", "code": "dumbbells", "name": "Dumbbells"},
  {"id": "c0e10000-0000-4000-8000-000000000003", "code": "resistance_band", "name": "Resistance band"},
  {"id": "c0e10000-0000-4000-8000-000000000004", "code": "kettlebell", "name": "Kettlebell"},
  {"id": "c0e10000-0000-4000-8000-000000000005", "code": "pull_up_bar", "name": "Pull-up bar"},
  {"id": "c0e10000-0000-4000-8000-000000000006", "code": "bench", "name": "Bench"},
  {"id": "c0e10000-0000-4000-8000-000000000007", "code": "jump_rope", "name": "Jump rope"},
  {"id": "c0e10000-0000-4000-8000-000000000008", "code": "chair", "name": "Chair"}
]''';

  /// The current version of each `legal_document_kind`
  /// (`docs/architecture/DATA_MODEL.md`, `legal_document_versions`). Only the
  /// real contract columns; the rendered title/summary shown to the user
  /// come from `features/onboarding/domain/legal_document_copy.dart` instead
  /// (bundled placeholder copy pending the external legal review tracked in
  /// `docs/STATUS.md`, "Current blockers"), matching what a live read would
  /// actually return.
  static const String legalDocumentsArabicJson = '''
[
  {"id": "1e6a1000-0000-4000-8000-0000000000a1", "document_kind": "terms", "locale": "ar", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000a2", "document_kind": "privacy", "locale": "ar", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000a3", "document_kind": "health_notice", "locale": "ar", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000a4", "document_kind": "age_eligibility", "locale": "ar", "version_label": "2026-08-01", "is_current": true}
]''';

  static const String legalDocumentsEnglishJson = '''
[
  {"id": "1e6a1000-0000-4000-8000-0000000000e1", "document_kind": "terms", "locale": "en", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000e2", "document_kind": "privacy", "locale": "en", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000e3", "document_kind": "health_notice", "locale": "en", "version_label": "2026-08-01", "is_current": true},
  {"id": "1e6a1000-0000-4000-8000-0000000000e4", "document_kind": "age_eligibility", "locale": "en", "version_label": "2026-08-01", "is_current": true}
]''';

  /// Published `program_releases` for browsing (`data-access.v1.md`,
  /// "Readable resources"), English embed. The first row is the release the
  /// enrollment fixture pins; the second carries an entitlement requirement
  /// the fixture user does not hold, so `ENTITLEMENT_REQUIRED` is reachable
  /// from the UI. The contract publishes no list fixture; ids are synthetic and
  /// frontend-owned (S13), and every enum value is a contracted one.
  static const String publishedProgramReleasesEnglishJson = '''
[
  {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
    "status": "published",
    "duration_weeks": 1,
    "sessions_per_week": 2,
    "difficulty": "beginner",
    "translations": [{"title": "Home Start", "description": "Two short sessions to build the habit."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000001"},
      {"id": "d1000000-0000-4000-8000-000000000002", "week_number": 1, "day_number": 4, "workout_release_id": "b1000000-0000-4000-8000-000000000002"}
    ]
  },
  {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5e",
    "status": "published",
    "duration_weeks": 4,
    "sessions_per_week": 3,
    "difficulty": "intermediate",
    "translations": [{"title": "Strength Plus", "description": "Twelve progressive sessions with dumbbells."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000011", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000002"},
      {"id": "d1000000-0000-4000-8000-000000000012", "week_number": 1, "day_number": 3, "workout_release_id": "b1000000-0000-4000-8000-000000000002"},
      {"id": "d1000000-0000-4000-8000-000000000013", "week_number": 1, "day_number": 5, "workout_release_id": "b1000000-0000-4000-8000-000000000001"}
    ]
  }
]''';

  /// The same list with the Arabic program translations.
  static const String publishedProgramReleasesArabicJson = '''
[
  {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
    "status": "published",
    "duration_weeks": 1,
    "sessions_per_week": 2,
    "difficulty": "beginner",
    "translations": [{"title": "بداية من المنزل", "description": "حصتان قصيرتان لبناء العادة."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000001"},
      {"id": "d1000000-0000-4000-8000-000000000002", "week_number": 1, "day_number": 4, "workout_release_id": "b1000000-0000-4000-8000-000000000002"}
    ]
  },
  {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5e",
    "status": "published",
    "duration_weeks": 4,
    "sessions_per_week": 3,
    "difficulty": "intermediate",
    "translations": [{"title": "قوة بلس", "description": "اثنتا عشرة حصة تصاعدية بالدمبل."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000011", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000002"},
      {"id": "d1000000-0000-4000-8000-000000000012", "week_number": 1, "day_number": 3, "workout_release_id": "b1000000-0000-4000-8000-000000000002"},
      {"id": "d1000000-0000-4000-8000-000000000013", "week_number": 1, "day_number": 5, "workout_release_id": "b1000000-0000-4000-8000-000000000001"}
    ]
  }
]''';

  /// `workout_releases` by id (`data-access.v1.md`, "Readable resources"),
  /// **without** the per-item `exercise_releases` embed, which the mock
  /// attaches from the exercise fixtures above so one exercise shape serves
  /// every read.
  ///
  /// The first release is the one the `start_workout` fixture snapshots
  /// (`b1000000-…01`: one warm-up block, one 60-second item `c1000000-…31`),
  /// so the mock's day-1 snapshot and its preview agree. The second
  /// (`b1000000-…02`) uses every contracted `block_kind`, the `reps` and
  /// `duration` target kinds, a multi-set item and a two-round circuit, so the
  /// player's sequencing is testable against mocks. The contract publishes no
  /// fixture for this resource; the shape follows its embed list and the
  /// `workout_blocks`/`workout_items` columns of the data model. S15 verifies
  /// the live read.
  static const String workoutReleaseOneEnglishJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000001",
  "release_number": 1,
  "estimated_duration_seconds": 120,
  "translations": [{"title": "Warm-up start", "notes": null}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000001",
      "sort_order": 1,
      "block_kind": "warmup",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000031", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    }
  ]
}''';

  static const String workoutReleaseOneArabicJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000001",
  "release_number": 1,
  "estimated_duration_seconds": 120,
  "translations": [{"title": "بداية الإحماء", "notes": null}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000001",
      "sort_order": 1,
      "block_kind": "warmup",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000031", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    }
  ]
}''';

  static const String workoutReleaseTwoEnglishJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000002",
  "release_number": 1,
  "estimated_duration_seconds": 900,
  "translations": [{"title": "Full body basics", "notes": "Two blocks plus a short circuit."}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000011",
      "sort_order": 1,
      "block_kind": "warmup",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000041", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000012",
      "sort_order": 2,
      "block_kind": "straight",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000042", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "target_kind": "reps", "target_min": 8, "target_max": 12, "sets": 2, "rest_seconds": 45, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000013",
      "sort_order": 3,
      "block_kind": "circuit",
      "rounds": 2,
      "rest_between_rounds_seconds": 60,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000043", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "reps", "target_min": 10, "target_max": null, "sets": 1, "rest_seconds": 15, "tempo": null},
        {"id": "c1000000-0000-4000-8000-000000000044", "sort_order": 2, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "target_kind": "duration", "target_min": 30, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000014",
      "sort_order": 4,
      "block_kind": "cooldown",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000045", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 45, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    }
  ]
}''';

  static const String workoutReleaseTwoArabicJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000002",
  "release_number": 1,
  "estimated_duration_seconds": 900,
  "translations": [{"title": "أساسيات الجسم كامل", "notes": "مجموعتان ودائرة قصيرة."}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000011",
      "sort_order": 1,
      "block_kind": "warmup",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000041", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000012",
      "sort_order": 2,
      "block_kind": "straight",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000042", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "target_kind": "reps", "target_min": 8, "target_max": 12, "sets": 2, "rest_seconds": 45, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000013",
      "sort_order": 3,
      "block_kind": "circuit",
      "rounds": 2,
      "rest_between_rounds_seconds": 60,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000043", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "reps", "target_min": 10, "target_max": null, "sets": 1, "rest_seconds": 15, "tempo": null},
        {"id": "c1000000-0000-4000-8000-000000000044", "sort_order": 2, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02", "target_kind": "duration", "target_min": 30, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    },
    {
      "id": "c2000000-0000-4000-8000-000000000014",
      "sort_order": 4,
      "block_kind": "cooldown",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000045", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01", "target_kind": "duration", "target_min": 45, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null}
      ]
    }
  ]
}''';

  /// A **loaded** exercise (SF3-A3): every exercise above is bodyweight
  /// (`"equipment": []`), so the load stepper's hidden/shown rule needs one
  /// that is not. Same detail shape as the rows above (`equipment` is the
  /// only material difference) and the same prescription numbers as the
  /// push-up item (8-12 reps, 2 sets, 45 s rest) so a test can swap one for
  /// the other without re-deriving the load arithmetic. Used only by
  /// `MockBackend._freeWorkoutRelease`'s `dumbbell-upper` listing (FW1's
  /// `FreeWorkoutFixtures`), not by `_catalogRows`/`_detailRows`: the catalog
  /// still lists only the 2 rows above, so no catalog/search/filter test
  /// count changes.
  static const String dumbbellShoulderPressDetailArabicJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e12",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "dumbbell-shoulder-press"},
  "translations": [{"name": "ضغط الدمبل للكتف", "summary": "تمرين أساسي للكتفين", "instruction_steps": ["اجلس أو قف وبيدك دمبل عند ارتفاع الكتف.", "ادفع الدمبل للأعلى حتى استقامة الذراعين.", "أنزل ببطء إلى ارتفاع الكتف وكرر."], "coaching_cues": ["حافظ على استقرار الجذع"]}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "shoulders"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [{"requirement": "required", "equipment": {"code": "dumbbells"}}],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_dumbbell_shoulder_press", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": []
}''';

  static const String dumbbellShoulderPressDetailEnglishJson = '''
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e12",
  "release_number": 1,
  "difficulty": "beginner",
  "hold": false,
  "exercise": {"slug": "dumbbell-shoulder-press"},
  "translations": [{"name": "Dumbbell shoulder press", "summary": "A foundational shoulder movement", "instruction_steps": ["Sit or stand tall with a dumbbell in each hand at shoulder height.", "Press the dumbbells overhead until the arms are straight.", "Lower slowly to shoulder height and repeat."], "coaching_cues": ["Keep the core steady"]}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "shoulders"}}, {"role": "secondary", "muscle_group": {"code": "triceps"}}],
  "equipment": [{"requirement": "required", "equipment": {"code": "dumbbells"}}],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_dumbbell_shoulder_press", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": []
}''';

  /// The free-workout release `_freeWorkoutRelease` substitutes for
  /// `dumbbell-upper`: one straight block, one item, the push-up item's exact
  /// numbers (`target_min` 8, `target_max` 12, `sets` 2, `rest_seconds` 45)
  /// over [dumbbellShoulderPressDetailArabicJson]/`...EnglishJson` instead.
  static const String workoutReleaseLoadedEnglishJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000003",
  "release_number": 1,
  "estimated_duration_seconds": 300,
  "translations": [{"title": "Dumbbell upper body", "notes": null}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000021",
      "sort_order": 1,
      "block_kind": "straight",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000051", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03", "target_kind": "reps", "target_min": 8, "target_max": 12, "sets": 2, "rest_seconds": 45, "tempo": null}
      ]
    }
  ]
}''';

  static const String workoutReleaseLoadedArabicJson = '''
{
  "id": "b1000000-0000-4000-8000-000000000003",
  "release_number": 1,
  "estimated_duration_seconds": 300,
  "translations": [{"title": "الجزء العلوي بالدمبل", "notes": null}],
  "blocks": [
    {
      "id": "c2000000-0000-4000-8000-000000000021",
      "sort_order": 1,
      "block_kind": "straight",
      "rounds": 1,
      "rest_between_rounds_seconds": 0,
      "items": [
        {"id": "c1000000-0000-4000-8000-000000000051", "sort_order": 1, "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03", "target_kind": "reps", "target_min": 8, "target_max": 12, "sets": 2, "rest_seconds": 45, "tempo": null}
      ]
    }
  ]
}''';

  /// `contracts/backend/data-export.v1.md` 1.0.0, "Example", completed with
  /// synthetic values so every key the readable summary reads is present
  /// (SB3b). One completed workout with one set, one withdrawn-then-renewed
  /// health notice, one active enrolment.
  static const String dataExportJson = '''
{
  "format": "azm-data-export",
  "format_version": 1,
  "generated_at": "2026-10-22T20:15:03.120934+00:00",
  "user_id": "5b0d2c9e-0f4e-4a7b-9a51-2f7d0c3e8a11",
  "locale": "ar",
  "account": {"id": "5b0d2c9e-0f4e-4a7b-9a51-2f7d0c3e8a11", "email": "user@example.test", "is_anonymous": false,
              "created_at": "2026-10-22T20:10:00+00:00", "last_sign_in_at": "2026-10-22T20:10:01+00:00", "providers": ["email"]},
  "profile": {"user_id": "5b0d2c9e-0f4e-4a7b-9a51-2f7d0c3e8a11", "display_name": null, "locale": "ar", "timezone": "Asia/Riyadh",
              "unit_system": "metric", "fitness_level": "beginner", "training_days_per_week": 3,
              "preferred_session_duration_seconds": 1200, "onboarding_completed_at": "2026-10-22T20:10:05+00:00",
              "created_at": "2026-10-22T20:10:02+00:00", "updated_at": "2026-10-22T20:10:05+00:00"},
  "goals": [{"code": "general_fitness", "name": "لياقة عامة", "created_at": "2026-10-22T20:10:03+00:00"}],
  "equipment": [],
  "consents": [
    {"consent_id": "c0ae0000-0000-4000-8000-0000000000a1", "document_kind": "terms", "locale": "ar", "version_label": "2026-08-01",
     "content_sha256": "0000000000000000000000000000000000000000000000000000000000000001", "source_url": null,
     "accepted_at": "2026-10-22T20:10:04+00:00", "is_current_version": true, "in_force": true, "changes": []},
    {"consent_id": "c0ae0000-0000-4000-8000-0000000000a3", "document_kind": "health_notice", "locale": "ar", "version_label": "2026-08-01",
     "content_sha256": "0000000000000000000000000000000000000000000000000000000000000003", "source_url": null,
     "accepted_at": "2026-10-22T20:10:04+00:00", "is_current_version": true, "in_force": true,
     "changes": [
       {"change_id": "cc000000-0000-4000-8000-000000000001", "client_change_id": "5c8107b8-0000-4000-8000-000000000001", "sequence_number": 1, "change": "withdrawn", "changed_at": "2026-10-23T08:00:00+00:00"},
       {"change_id": "cc000000-0000-4000-8000-000000000002", "client_change_id": "5c8107b8-0000-4000-8000-000000000002", "sequence_number": 2, "change": "renewed", "changed_at": "2026-10-24T08:00:00+00:00"}
     ]}
  ],
  "body_measurements": [],
  "entitlements": [],
  "enrollments": [{"id": "e1000000-0000-4000-8000-000000000001", "status": "active", "started_on": "2026-10-24",
                   "program_key": "home-start", "program_title": "البداية المنزلية", "adjustments": []}],
  "workout_sessions": [{"id": "f1000000-0000-4000-8000-000000000001", "client_session_id": "f2000000-0000-4000-8000-000000000001",
                        "enrollment_id": "e1000000-0000-4000-8000-000000000001", "program_day_id": "d1000000-0000-4000-8000-000000000001",
                        "status": "completed", "started_at": "2026-10-24T17:00:00+00:00", "finished_at": "2026-10-24T17:20:00+00:00",
                        "finished_local_date": "2026-10-24", "active_duration_seconds": 1100,
                        "workout_key": "full-body-a", "workout_title": "الجسم كاملًا أ",
                        "feedback": {"session_id": "f1000000-0000-4000-8000-000000000001", "feel": "just_right", "quit_reason": null},
                        "exercises": [{"id": "f3000000-0000-4000-8000-000000000001", "sort_order": 1, "exercise_key": "squat",
                                       "exercise_name": "قرفصاء", "prescription": {"sets": 1},
                                       "set_logs": [{"id": "f4000000-0000-4000-8000-000000000001", "client_set_id": "f5000000-0000-4000-8000-000000000001",
                                                     "round_number": 1, "set_number": 1, "completion_state": "completed", "reps": 12,
                                                     "load_kg": 10.00, "duration_seconds": null, "distance_metres": null, "rpe": null,
                                                     "performed_at": "2026-10-24T17:05:00+00:00"}]}]}],
  "export_requests": [{"client_request_id": "17150b82-0000-4000-8000-000000000001", "requested_at": "2026-10-24T18:00:00+00:00"}]
}''';

  static Map<String, dynamic> decode(String json) =>
      jsonDecode(json) as Map<String, dynamic>;

  static List<Map<String, dynamic>> decodeList(String json) =>
      (jsonDecode(json) as List<dynamic>).cast<Map<String, dynamic>>();
}
