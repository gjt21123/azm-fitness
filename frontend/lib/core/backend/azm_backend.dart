import '../../features/auth/domain/auth_event.dart';
import '../../features/paywall/domain/premium.dart';
import '../models/catalog.dart';
import '../models/content_section.dart';
import '../models/custom_workout.dart';
import '../models/data_rights.dart';
import '../models/enrollment.dart';
import '../models/free_workout.dart';
import '../models/legal_document.dart';
import '../models/metrics.dart';
import '../models/profile.dart';
import '../models/program_listing.dart';
import '../models/reference_option.dart';
import '../models/workout.dart';
import '../models/workout_release.dart';
import 'body_measurement.dart';
import 'enrollment_adjustment.dart';
import 'program_listing_row.dart';
import 'program_restart.dart';
import 'progress_reset.dart';
import 'session_feedback_row.dart';

export 'body_measurement.dart';
export 'enrollment_adjustment.dart';
export 'program_listing_row.dart';
export 'program_restart.dart';
export 'progress_reset.dart';
export 'session_feedback_row.dart';

/// The one boundary between the app and the backend.
///
/// It exists because the app has two real implementations: contract mocks
/// (default) and Supabase. Everything above this interface deals in typed
/// models and [AzmFailure]; nothing above it sees a raw JSON map or a
/// `PostgrestException`.
///
/// The auth methods are the one exception to the [AzmFailure] rule: auth has
/// no accepted error contract the way the Data API and RPCs do, so they throw
/// `AuthFailure`
/// (`features/auth/domain/auth_failure.dart`) instead. Every other method
/// keeps throwing [AzmFailure] as before.
abstract interface class AzmBackend {
  // --- Auth: email/password (D-001) ----------------------------------------

  /// Creates the account and sends a confirmation email. Does not sign in.
  Future<void> signUpWithPassword({
    required String email,
    required String password,
  });

  /// Signs in and returns the caller's profile, or null when no row exists
  /// yet (mirrors [fetchProfile]).
  Future<Profile?> signInWithPassword({
    required String email,
    required String password,
  });

  Future<void> signOut();

  /// Re-sends the confirmation email for an account that has not confirmed
  /// yet. Never reveals whether the address has an account.
  Future<void> resendConfirmationEmail({required String email});

  /// Sends a reset link. Never reveals whether the address has an account.
  Future<void> requestPasswordReset({required String email});

  /// Sets a new password on the session the recovery deep link established
  /// (`PUT /auth/v1/user`). There is no token argument: GoTrue verified the
  /// emailed link itself and the app only ever holds the resulting session
  /// (`contracts/backend/auth-email.v1.md`, client obligation 2).
  Future<void> updatePassword({required String newPassword});

  /// Auth state changes, including the ones a deep link causes.
  ///
  /// A broadcast stream. Failures while establishing a session from a deep
  /// link arrive as stream errors of type `AuthFailure`.
  Stream<AuthEvent> get authEvents;

  /// The most recent [authEvents] value, or null before the first one.
  ///
  /// The deep-link screens need it because the session can be established
  /// before they are mounted; [authEvents] is a broadcast stream and does not
  /// replay.
  AuthEvent? get lastAuthEvent;

  /// Whether a session exists **right now**, asked of the implementation
  /// rather than inferred from the last delivered [authEvents] value.
  ///
  /// Session restore needs a synchronous, authoritative answer at the moment
  /// it is asked. `lastAuthEvent` cannot give one on a cold start: gotrue
  /// 2.27.2 backs `onAuthStateChange` with a `ReplaySubject` and
  /// `Supabase.initialize` emits `initialSession` into it before
  /// `SupabaseBackend` subscribes, so the replayed event only lands a
  /// microtask later — after `bootstrap.dart` has already asked. Reading the
  /// client's own `currentSession` instead is what fixes DEF-04 (the owner's
  /// field test of 2026-09-10: every relaunch went to `/auth`).
  bool get hasCurrentSession;

  /// Hands an incoming `com.azm.fit://auth/*` link to the implementation so it
  /// can establish the session it carries. Links that are not auth callbacks
  /// are ignored.
  Future<void> handleAuthDeepLink(Uri uri);

  // --- Guest identity and account linking (D-029, auth-guest.v1) ------------
  //
  // These throw `AuthFailure` like the email methods above. Linking keeps the
  // user id, so nothing is copied and no consent is re-recorded
  // (`contracts/backend/auth-guest.v1.md`, "Saving progress").

  /// Whether the session that exists right now belongs to a guest (an
  /// anonymous Supabase user). False when there is no session.
  bool get currentSessionIsGuest;

  /// `signInAnonymously()`. Only called after the four consents were given on
  /// the "before you start" screen (ADR-0008 §5).
  Future<void> signInAsGuest();

  /// Adds [email] to the current guest (`updateUser(email)`); GoTrue emails a
  /// confirmation link to `com.azm.fit://auth/confirm`. A password can only
  /// be set once the email is confirmed (measured: `422 validation_failed`
  /// before that). An address that already has an account fails with
  /// `AuthFailureReason.emailAlreadyRegistered` (`422 email_exists`).
  Future<void> linkEmail({required String email});

  /// Links a Google identity to the current guest
  /// (`linkIdentityWithIdToken`). Fails with
  /// `AuthFailureReason.identityAlreadyExists` when it belongs to another
  /// account, and `AuthFailureReason.providerDisabled` when the server has
  /// Google switched off (`400 provider_disabled`).
  Future<void> linkGoogle({required String idToken, String? accessToken});

  /// Returning user with Google (`signInWithIdToken`). Replaces any guest
  /// session on this device; the guest's data is not merged. Returns the
  /// caller's profile, or null when it has none yet.
  Future<Profile?> signInWithGoogle({
    required String idToken,
    String? accessToken,
  });

  // --- Direct data access (data access contract v1) -------------------------

  /// The caller's own profile, or null when no row exists yet.
  Future<Profile?> fetchProfile();

  /// Active `goals`, ordered and translated for [locale] (onboarding, UI-03).
  Future<List<Goal>> fetchGoals({required String locale});

  /// Active `equipment`, ordered and translated for [locale] (onboarding,
  /// UI-03; also the catalog equipment filter's option list).
  Future<List<EquipmentOption>> fetchEquipment({required String locale});

  /// Active `muscle_groups`, ordered and translated for [locale].
  ///
  /// The catalog's muscle filter and its labels come from here rather than
  /// from the rows of the current page: under server-side filtering the
  /// current page no longer holds the values being filtered away
  /// (`data-access.v1.md` 1.0.3, "Filters").
  Future<List<MuscleGroupOption>> fetchMuscleGroups({required String locale});

  /// The current version of every `legal_document_kind`, in [locale]
  /// (onboarding consents, UI-03).
  Future<List<LegalDocumentVersion>> fetchCurrentLegalDocuments({
    required String locale,
  });

  /// One page of published exercise releases for the catalog.
  ///
  /// The search term and all three filters in [query] are applied by the
  /// server, in one round trip, with the total order and the `count=exact`
  /// total that `data-access.v1.md` 1.0.3 specifies. `CatalogQuery.limit`
  /// must stay at or below 50.
  Future<CatalogPage> fetchExerciseReleases(CatalogQuery query);

  /// A published release by id for the detail route, with the fields only the
  /// detail screen reads (`instruction_steps`, `coaching_cues`, alternatives).
  /// A missing id returns null; retired releases remain readable only when the
  /// backend allows the caller to resolve a historical reference.
  Future<ExerciseReleaseSummary?> fetchExerciseRelease({
    required String locale,
    required String exerciseReleaseId,
  });

  /// The published workout releases containing [exerciseReleaseId] (D-028),
  /// in the contract's total order `id.asc`, at most one page of 50
  /// (`data-access.v1.md` 1.2.2). Each row names the published programme
  /// releases that schedule it.
  Future<List<ExerciseWorkoutView>> fetchWorkoutsWithExercise({
    required String locale,
    required String exerciseReleaseId,
  });

  /// Resolves media at render time. Bundled placeholders return null because
  /// the UI loads their local fallback; storage media returns a short-lived
  /// signed URL. Neither result is persisted.
  Future<String?> resolveMediaUrl(MediaAsset asset);

  /// The caller's `active` enrollment with its pinned release and schedule,
  /// or null when the user is not enrolled.
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  });

  /// Published program releases for browsing (UI-07/UI-08), translated for
  /// [locale], with their schedule days: the releases of
  /// [fetchProgramListings] in its order. CL1b (CNT6-F2, PI1a-F01): only a
  /// programme with a listed, unmarked `program_listings` row is returned, so
  /// the twelve personal-plan templates and an unlisted programme never show
  /// in the catalog or in search.
  Future<List<ProgramReleaseView>> fetchPublishedProgramReleases({
    required String locale,
  });

  /// The challenge catalog (data-access 1.8.0 "Programme families" with
  /// 1.10.0's `personal_level=is.null`): each listed programme's published
  /// release with its listing, in `sort_order`. One unpaged read capped at
  /// the contract's 50-row client page (26 rows in content 2.1.0).
  Future<List<ProgramListing>> fetchProgramListings({required String locale});

  /// The "Customised for you" lookup (data-access 1.10.0): the template
  /// listed for one `(personal_level, personal_focus)` pair with its
  /// published release in [locale], or null when none is listed.
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  });

  /// The listed sections of [surface] (data-access 1.8.0 "Sections") with
  /// their translations and items, in `sort_order`. An empty answer is
  /// normal (RFC-0009 §C.3.4); the caller falls back to its built-in order.
  Future<List<ContentSection>> fetchContentSections({
    required SectionSurface surface,
    required String locale,
  });

  /// A workout release by id, from a program day, with its blocks and items
  /// in `sort_order` and each item's exercise release embedded for [locale].
  /// A missing id returns null.
  Future<WorkoutReleaseView?> fetchWorkoutRelease({
    required String locale,
    required String workoutReleaseId,
  });

  /// The caller's own `workout_sessions` rows for one enrollment, newest
  /// first, all statuses. The schedule marks a program day completed from
  /// these. The player converges through [fetchSessionByClientId] instead,
  /// which also finds a free session (data-access 1.1.0).
  Future<List<WorkoutSessionSummary>> fetchEnrollmentSessions({
    required String enrollmentId,
  });

  /// The caller's whole `workout_sessions` history, newest first, every
  /// status and **every enrollment they have ever held** — including one they
  /// left or completed (`data-access.v1.md` 1.0.5, "own history").
  ///
  /// [fetchEnrollmentSessions] answers the runtime's question ("what has this
  /// enrollment done?"); this answers the history screen's ("what has this
  /// person done?"). Each row carries its `enrollment_id`, the server's own
  /// `finished_local_date` stamp and its scheduled program day, so a session
  /// of a program that is no longer active can still be dated and labelled
  /// without loading that program's release.
  Future<List<WorkoutSessionSummary>> fetchSessionHistory();

  // --- Premium state (data-access 1.0.6, ADR-0009) -------------------------
  //
  // Read-only display state for the paywall placement rules; the RPCs stay
  // authoritative (`ENTITLEMENT_REQUIRED`).

  /// The caller's own unrevoked `premium` grants, newest end first
  /// (`data-access.v1.md` 1.0.6, "Own premium state"). A guest reads `[]`.
  Future<List<PremiumGrant>> fetchOwnPremiumGrants();

  /// The ids of program releases that carry an entitlement requirement
  /// (`program_release_entitlements`, readable to every session). A release
  /// absent from the set is free (ADR-0009 §1).
  Future<Set<String>> fetchGatedProgramReleaseIds();

  /// The listed free workouts for Discover (data-access 1.1.0, "Free
  /// workouts"), translated for [locale], in the total order
  /// `focus, difficulty, sort_order`. One unpaged read. A row whose workout
  /// has no published release is dropped.
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  });

  /// ONB2: every listed `program_listings` row with its published release
  /// id, the personal-plan templates included (data-access 1.10.0, the
  /// "Customised for you" lookup reads the markers). The onboarding plan
  /// step applies PLN1's rule and fallbacks to these rows; no catalog or
  /// search screen may show a marked row.
  Future<List<ProgramListingRow>> fetchProgramListingRows();

  /// The end of the global free-access promotion, or null when none is set
  /// (`public.free_access_state`, `metrics.v1.md`, S17). While
  /// `now < free_access_until` the server treats every release as
  /// accessible, so the client shows no paywall (SP1b).
  Future<DateTime?> fetchFreeAccessUntil();

  // --- Custom workouts (data-access 1.6.0, RFC-0008) ------------------------
  //
  // Building and editing are online only (RFC-0008 Q-7); running is
  // offline-capable through [startCustomWorkout] and the replay path.

  /// The listed `custom_library_entries` with each exercise's published
  /// release in [locale], ranked entries first
  /// (`order=recommended_rank.asc.nullslast,exercise_id.asc`). About 30 rows,
  /// not paged. An entry whose exercise has no published release is dropped.
  Future<List<CustomLibraryEntry>> fetchCustomLibrary({required String locale});

  /// The approved media slots of the stable [exerciseId] (data-access 1.8.0,
  /// RFC-0009 §F): every variant and role, for `resolveExerciseImage`. Empty
  /// when nothing is bound yet, which is every exercise on development.
  Future<List<ExerciseMediaSlot>> fetchExerciseMediaSlots({
    required String exerciseId,
  });

  /// The caller's own definitions with their items, newest first
  /// (`order=updated_at.desc,id.asc`, items by `sort_order`).
  Future<List<CustomWorkout>> fetchCustomWorkouts();

  /// `save_custom_workout` (rpc-custom-workout 1.0.0). [baseRevision] null
  /// creates; the loaded revision edits. Keep the id and the base across a
  /// retry: an applied save answers `replayed: true`. Throws
  /// `CUSTOM_WORKOUT_CONFLICT`, `CUSTOM_WORKOUT_NOT_FOUND`,
  /// `CUSTOM_WORKOUT_LIMIT_REACHED`, `CUSTOM_EXERCISE_UNAVAILABLE` and the
  /// shared validation codes; none is retried automatically.
  Future<CustomWorkout> saveCustomWorkout({
    required String customWorkoutId,
    required int? baseRevision,
    required String name,
    required int restSeconds,
    required List<CustomWorkoutItem> items,
  });

  /// `DELETE custom_workouts?id=eq.<id>` (`Prefer: return=minimal`).
  /// Idempotent: a second call, or another user's id, deletes nothing.
  /// History keeps the session's title (`on delete set null`).
  Future<void> deleteCustomWorkout(String customWorkoutId);

  /// `start_custom_workout` (rpc-workout-runtime 1.4.0): starts the items
  /// the device played, each its resolved published release. Shares the
  /// idempotency key space of the other starts; a replay compares the
  /// ordered items only. [customWorkoutId] is stored only when it is still
  /// the caller's definition.
  Future<StartWorkoutResult> startCustomWorkout({
    required String clientSessionId,
    required String customWorkoutId,
    required String title,
    required int restSeconds,
    required List<CustomWorkoutStartItem> items,
    required DateTime startedAt,
  });

  // --- Progress metrics (metrics contract v1) -------------------------------
  //
  // Every object is read-only and scoped to the caller; none needs
  // pagination (`contracts/backend/metrics.v1.md`, "Conventions").

  /// Lifetime totals. Always answers, even for a brand-new caller (all
  /// zeros).
  Future<MetricsTotals> fetchMetricsTotals();

  /// This ISO week's progress toward the profile's training-day goal, or
  /// null when the caller has no `profiles` row yet.
  Future<MetricsWeeklyGoal?> fetchMetricsWeeklyGoal();

  /// One row per enrollment the caller has ever had, any status.
  Future<List<MetricsProgramProgress>> fetchMetricsProgramProgress();

  /// The current daily streak. Always answers, even for a caller with no
  /// `profiles` row yet.
  Future<CurrentStreak> fetchCurrentStreak();

  /// `metrics_best_streak()` (metrics 1.2.0): the longest run and the current
  /// run under the same rule. Always answers; no history reads zeros.
  Future<BestStreak> fetchBestStreak();

  // --- Body measurements (data-access 1.5.0, RFC-0007 §C.1) ----------------
  //
  // Permanent accounts only, and writes only while the health notice is in
  // force (1.4.0): a guest or a withdrawn notice answers `forbidden`.

  /// The caller's weight series, oldest day first
  /// (`weight_kg=not.is.null&order=local_date.asc,id.asc`).
  Future<List<BodyMeasurementRow>> fetchWeightMeasurements();

  /// The caller's latest row with a height
  /// (`height_m=not.is.null&order=local_date.desc,id.asc&limit=1`), or null.
  Future<BodyMeasurementRow?> fetchLatestHeightMeasurement();

  /// The day upsert (`on_conflict=user_id,local_date`, merge duplicates,
  /// `columns` naming only the sent value): exactly one of [weightKg] and
  /// [heightM]. The server derives the day from [measuredAt]; a weight and a
  /// height of one day merge into one row, and a retry leaves the same
  /// values. `201` (inserted) and `200` (merged) are both success.
  Future<BodyMeasurementRow> upsertBodyMeasurement({
    required String clientMeasurementId,
    required DateTime measuredAt,
    double? weightKg,
    double? heightM,
  });

  // --- Enrollment RPCs (program enrollment RPCs v1) -------------------------

  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  });

  Future<LeaveProgramResult> leaveProgram({required String enrollmentId});

  /// `restart_program` (rpc-program-enrollment 1.2.0, RFC-0011 §F, DR7):
  /// "Restart plan". Ends the caller's enrolment [enrollmentId] (active, or
  /// completed with no other active one) and starts a new one at day 1 on
  /// the programme's published release, in one transaction; nothing is
  /// deleted. [clientEnrollmentId] is the new enrolment's id and the
  /// idempotency key: keep it until a success. Never queued offline.
  Future<ProgramRestartResult> restartProgram({
    required String enrollmentId,
    required String clientEnrollmentId,
  });

  // --- Workout runtime RPCs (workout runtime RPCs v1) ----------------------

  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  });

  /// `start_free_workout` (rpc-workout-runtime 1.1.0, RFC-0003): starts the
  /// listed workout release the user previewed, with no enrolment. Shares
  /// the idempotency key space of [startWorkout]; each refuses the other's
  /// ids with `IDEMPOTENCY_PAYLOAD_MISMATCH`.
  Future<StartWorkoutResult> startFreeWorkout({
    required String clientSessionId,
    required String workoutReleaseId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  });

  /// One of the caller's sessions by its `client_session_id`, of either kind,
  /// or null (data-access 1.1.0, "One session by its client id"). The player
  /// converges through it after `SESSION_NOT_ACTIVE` and reads the other
  /// session's start after `SESSION_ACTIVE_EXISTS`.
  Future<WorkoutSessionSummary?> fetchSessionByClientId(String clientSessionId);

  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  });

  Future<CompleteWorkoutResult> completeWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    required int activeDurationSeconds,
  });

  /// `abandon_workout` (rpc-workout-runtime 1.6.0, RFC-0010 §C.3): the
  /// server decides the verdict, `partial` when the session holds a
  /// completed set, else `abandoned`. [activeDurationSeconds] is the
  /// measured active time, always sent by this build; null is the
  /// deprecated form (the server then stores the elapsed time), kept only
  /// for a session this device never measured.
  Future<AbandonWorkoutResult> abandonWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    int? activeDurationSeconds,
  });

  /// `resume_workout` (rpc-workout-runtime 1.6.0, RFC-0010 §C.4): Continue
  /// x % from History. Creates [clientSessionId] as a new active session
  /// linked to the caller's partial session [sourceClientSessionId], with a
  /// copy of its snapshot and `resume.next_sort_order` where play starts.
  /// A replay with the same pair answers `created: false`.
  /// `SESSION_NOT_RESUMABLE` (`reason`) hides Continue.
  Future<StartWorkoutResult> resumeWorkout({
    required String clientSessionId,
    required String sourceClientSessionId,
    required DateTime startedAt,
  });

  // --- Session feedback (data-access 1.2.0, RFC-0004) ----------------------

  /// Upserts the caller's answer for one finished session
  /// (`POST /rest/v1/session_feedback?on_conflict=session_id`, merge
  /// duplicates). Only the non-null columns are sent, so a later `feel`
  /// keeps an earlier `quit_reason`. Sent after the closing call; a
  /// `FEEDBACK_INVALID` failure ([isFeedbackInvalid]) means drop the answer.
  Future<void> upsertSessionFeedback({
    required String sessionId,
    String? feel,
    String? quitReason,
  });

  /// The caller's own `session_feedback` rows, newest first
  /// (`order=created_at.desc,session_id.asc`), for the suggestion rule of
  /// RFC-0004 §D.4.
  Future<List<SessionFeedbackRow>> fetchSessionFeedback();

  // --- Difficulty level (RFC-0004 §C.3, §D.3) ------------------------------

  /// The newest `program_enrollment_adjustments` row of [enrollmentId]
  /// (`order=sequence_number.desc&limit=1`), or null for level 0.
  Future<EnrollmentAdjustment?> fetchCurrentAdjustment({
    required String enrollmentId,
  });

  /// `adjust_program_difficulty` (rpc-workout-runtime 1.2.0). Idempotent on
  /// [clientAdjustmentId]; network only, never queued (§C.3). Undo sends the
  /// undone row's `previous_level` with [AdjustmentSource.undo].
  Future<EnrollmentAdjustment> adjustProgramDifficulty({
    required String clientAdjustmentId,
    required String enrollmentId,
    required int level,
    required AdjustmentSource source,
  });

  /// The difficulty level each of the caller's sessions was snapshotted at,
  /// by session id, from `session_exercises.prescription->adjustment`
  /// embedded in the whole-history read (data-access 1.2.0, "Snapshot").
  /// Sessions at level 0 are absent.
  Future<Map<String, int>> fetchSessionAdjustmentLevels();

  // --- Onboarding write sequence (data access contract v1, "Onboarding
  // completion sequence") --------------------------------------------------
  //
  // Call in this order: [upsertProfilePreferences], [replaceUserGoals],
  // [replaceUserEquipment], [insertConsents], then [completeOnboarding].

  /// Upserts the profile's onboarding preferences. Does not touch
  /// `onboarding_completed_at`. [weekStartsOn] (ISO 1–7) is sent only when
  /// given, so an editor that does not ask for it keeps the stored value.
  Future<void> upsertProfilePreferences({
    required String locale,
    required String timezone,
    required UnitSystem unitSystem,
    required FitnessLevel fitnessLevel,
    required int trainingDaysPerWeek,
    required int preferredSessionDurationSeconds,
    String? displayName,
    int? weekStartsOn,
  });

  /// `PATCH profiles?user_id=eq.<uid>` `{"week_starts_on": …}` (data-access
  /// 1.5.0): the first day of the week, ISO 1–7. Settings edits it; it moves
  /// `metrics_weekly_goal.week_start`.
  Future<void> updateWeekStartsOn(int weekStartsOn);

  /// Replaces the caller's `user_goals` rows with [goalIds].
  Future<void> replaceUserGoals(List<String> goalIds);

  /// Replaces the caller's `user_equipment` rows with [equipmentIds]. An
  /// empty list is valid: "no equipment".
  Future<void> replaceUserEquipment(List<String> equipmentIds);

  /// Inserts one `user_consents` row per id in [legalDocumentVersionIds].
  /// Fails with `CONSENT_VERSION_NOT_CURRENT` if a version has been
  /// superseded since it was fetched.
  Future<void> insertConsents(List<String> legalDocumentVersionIds);

  /// The final step: upserts `onboarding_completed_at`. Fails with
  /// `CONSENTS_MISSING` or `ONBOARDING_INCOMPLETE` when a prerequisite from
  /// the earlier steps is missing.
  Future<Profile> completeOnboarding();

  /// SB2 (`contracts/backend/rpc-account.v1.md`, ADR-0010): deletes the
  /// caller's account and every row it owns, then ends the session on this
  /// device. A retry whose account is already gone completes normally: the
  /// server answers `AUTH_REQUIRED` and that means "already deleted" here.
  /// Throws [AzmFailure] otherwise (`network` while offline; nothing is
  /// queued).
  Future<void> deleteMyAccount();

  // --- Data-subject rights (RFC-0005, D-042) --------------------------------
  //
  // Online only and never queued (RFC-0005 §E.3); the caller runs its local
  // wipe only after one of these answered.

  /// The consent status read (`data-access.v1.md` 1.3.0): every own
  /// `user_consents` row with its version and its `user_consent_changes`,
  /// latest change first.
  Future<List<ConsentGrant>> fetchConsentStatus();

  /// `change_consent` for the health notice, the only document withdrawable
  /// without deleting the account (`rpc-account.v1.md` 1.1.0). Idempotent on
  /// [clientChangeId]. A withdrawal sends the fixed confirmation token and
  /// destroys the training and body records in the same transaction.
  Future<ConsentChangeResult> changeHealthNoticeConsent({
    required String clientChangeId,
    required ConsentChangeKind change,
  });

  /// `delete_training_history` (SET-10 "Delete my training history"):
  /// destroys the training and body records, keeps the account. A retry
  /// answers zeros.
  Future<DeletedTrainingRecords> deleteTrainingHistory();

  /// `reset_progress` (`rpc-account.v1.md` 1.2.0, RFC-0010 §F, PRG2):
  /// "Restart progress". Deletes the caller's sessions and enrolments up to
  /// a cutoff recorded once per [clientRequestId]; keeps body data, body
  /// goals, custom workouts, profile and consents. Keep [clientRequestId]
  /// until it succeeds: a retry deletes nothing created after the first
  /// call. Never queued offline.
  Future<ProgressResetResult> resetProgress({required String clientRequestId});

  /// One call of the paged `export_my_data` (`data-export.v1.md` 1.1.0):
  /// [sections] (contract names, non-empty) and, for a later
  /// `workout_sessions` page, the [afterSessionId] cursor. Every call of one
  /// export reuses [clientRequestId], so the export takes one of the three
  /// daily slots and a retried page is free. Only the implementations and
  /// `features/privacy/application/data_export_controller.dart` know the
  /// call; `features/privacy/data/data_export_assembly.dart` joins the pages.
  Future<DataExportPage> exportMyDataPage({
    required String clientRequestId,
    required List<String> sections,
    String? afterSessionId,
  });
}
