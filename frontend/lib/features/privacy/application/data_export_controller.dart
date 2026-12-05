import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/data_rights.dart';
import '../../profile/application/device_profile.dart';
import '../../progress/application/body_metrics.dart';
import '../../reminders/application/reminders_controller.dart';
import '../../workout/application/workout_preferences.dart';
import '../data/data_export_assembly.dart';
import '../data/data_export_files.dart';
import '../data/data_export_summary.dart';
import '../data/device_summary.dart';

/// Where the "Download my data" sheet is (RFC-0005 §D.4, §E.2).
enum DataExportPhase {
  /// What is included, what is not, and that anyone the file is shared with
  /// can read it.
  intro,

  /// The `export_my_data` pages are in flight, or the files are being
  /// written; [DataExportState.sessions] counts the sessions received.
  preparing,

  /// The system share sheet is open.
  sharing,

  /// The share sheet was dismissed: the files stay until "Done" or the sheet
  /// closes, so the user can share again ("File ready").
  ready,

  /// Shared; the files are already deleted.
  shared,

  /// No connection: nothing was sent or queued.
  offline,

  /// `RATE_LIMITED`: [DataExportState.retryAfter] says when.
  rateLimited,

  /// `PAYLOAD_TOO_LARGE`: the support path handles it.
  tooLarge,

  /// Any other failure; [DataExportState.failure] holds it. A server error
  /// on a page, a statement timeout included, was already retried once;
  /// "Try again" continues from that page with the same request id, which
  /// the server answers for free.
  failed,
}

class DataExportState {
  const DataExportState(
    this.phase, {
    this.failure,
    this.retryAfter,
    this.sessions = 0,
    this.retrying = false,
  });

  final DataExportPhase phase;
  final AzmFailure? failure;
  final Duration? retryAfter;

  /// While [DataExportPhase.preparing]: the workout sessions received so far.
  final int sessions;

  /// While [DataExportPhase.preparing]: a page answered a server error and is
  /// being asked again.
  final bool retrying;

  /// A `5xx`, `57014` included: "it took too long, try again", never a data
  /// loss.
  bool get serverError => failure?.kind == AzmErrorKind.server;
}

/// The "Download my data" flow over the paged export (`data-export.v1.md`
/// 1.1.0): the first call names every section, then `workout_sessions` is
/// paged by `next_after_session_id` until it is null. One request id per
/// sheet is reused by every page and every retry, so one export takes one
/// of the three slots per 24 hours and a dropped connection or a timeout
/// never costs a second one.
class DataExportController extends AutoDisposeNotifier<DataExportState> {
  late String _requestId;
  int _generation = 0;
  List<String> _paths = const <String>[];

  /// The pages received so far. Kept across a failed page so "Try again"
  /// continues from it; dropped on cancel, so a later start begins again
  /// (a free replay of the same request id).
  DataExportAssembly? _assembly;

  late DataExportFiles _files;

  @override
  DataExportState build() {
    _requestId = ClientIds.newId();
    _files = ref.read(dataExportFilesProvider);
    // The sheet closed: nothing of the export stays on the device.
    ref.onDispose(_files.deleteAll);
    return const DataExportState(DataExportPhase.intro);
  }

  /// Builds the export and opens the share sheet. [l10n] and [languageCode]
  /// are the UI language, which the readable summary is written in.
  Future<void> start(AppL10n l10n, String languageCode) async {
    if (state.phase == DataExportPhase.preparing ||
        state.phase == DataExportPhase.sharing) {
      return;
    }
    final generation = ++_generation;
    state = DataExportState(
      DataExportPhase.preparing,
      sessions: _assembly?.sessionCount ?? 0,
    );
    final Map<String, Object?> export;
    try {
      final assembled = await _fetchPages(generation);
      if (assembled == null) return;
      export = assembled;
    } on AzmFailure catch (failure) {
      if (generation != _generation) return;
      state = switch (failure) {
        _ when failure.kind == AzmErrorKind.network => const DataExportState(
          DataExportPhase.offline,
        ),
        _ when failure.code == AzmErrorCode.rateLimited => DataExportState(
          DataExportPhase.rateLimited,
          retryAfter: failure.retryAfter,
        ),
        _ when failure.code == AzmErrorCode.payloadTooLarge =>
          const DataExportState(DataExportPhase.tooLarge),
        _ => DataExportState(DataExportPhase.failed, failure: failure),
      };
      return;
    }
    if (generation != _generation) return;
    try {
      final reminders = ref.read(remindersControllerProvider).reminders;
      // RFC-0007 §E: what stays on this phone. Weight and height are listed
      // only while the device holds them (a guest, or before the Q-6 copy).
      final deviceBody =
          ref.read(bodyMetricsAccessProvider) == BodyMetricsAccess.device
          ? ref.read(bodyMetricsControllerProvider)
          : null;
      final html = renderDataExportSummary(
        export: export,
        l10n: l10n,
        languageCode: languageCode,
        deviceLines: deviceSummaryLines(
          l10n: l10n,
          reminders: reminders.length,
          reactions: ref.read(exerciseReactionsControllerProvider),
          edits: ref.read(workoutEditsControllerProvider),
          profile: ref.read(deviceProfileControllerProvider),
          deviceWeightKg: deviceBody?.weightKg,
          deviceHeightCm: deviceBody?.heightCm,
        ),
      );
      _paths = await _files.write(
        export: export,
        summaryHtml: html,
        localDate: DateTime.now(),
      );
    } on Object catch (error) {
      if (generation != _generation) return;
      state = DataExportState(
        DataExportPhase.failed,
        failure: AzmFailure(kind: AzmErrorKind.unknown, cause: error),
      );
      return;
    }
    _assembly = null;
    if (generation != _generation) {
      await _deleteFiles();
      return;
    }
    await _share(l10n);
  }

  /// Requests the missing pages; null when the export was cancelled or
  /// restarted meanwhile.
  Future<Map<String, Object?>?> _fetchPages(int generation) async {
    final backend = ref.read(backendProvider);
    var restarted = false;
    while (true) {
      final assembly = _assembly;
      // Every page arrived before writing the files failed.
      if (assembly != null && assembly.complete) return assembly.build();
      final DataExportPage page;
      try {
        page = await _fetchPage(
          backend,
          generation,
          sections: assembly == null
              ? dataExportSections
              : const <String>[dataExportSessionsSection],
          afterSessionId: assembly?.nextAfterSessionId,
        );
      } on AzmFailure catch (failure) {
        if (generation != _generation) return null;
        // The cursor is gone (for example the history was reset on another
        // device between pages): begin again with the same request id, once.
        if (assembly != null &&
            !restarted &&
            failure.code == AzmErrorCode.invalidArgument &&
            failure.details['field'] == 'p_after_session_id') {
          restarted = true;
          _assembly = null;
          continue;
        }
        rethrow;
      }
      if (generation != _generation) return null;
      final current = assembly == null
          ? DataExportAssembly(page)
          : (assembly..add(page));
      _assembly = current;
      if (current.complete) return current.build();
      state = DataExportState(
        DataExportPhase.preparing,
        sessions: current.sessionCount,
      );
    }
  }

  /// One page; a server error (`5xx`, `57014`) is asked again once at once,
  /// with the same request id and cursor, before it reaches the user.
  Future<DataExportPage> _fetchPage(
    AzmBackend backend,
    int generation, {
    required List<String> sections,
    String? afterSessionId,
  }) async {
    Future<DataExportPage> call() => backend.exportMyDataPage(
      clientRequestId: _requestId,
      sections: sections,
      afterSessionId: afterSessionId,
    );
    try {
      return await call();
    } on AzmFailure catch (failure) {
      if (failure.kind != AzmErrorKind.server || generation != _generation) {
        rethrow;
      }
      state = DataExportState(
        DataExportPhase.preparing,
        sessions: _assembly?.sessionCount ?? 0,
        retrying: true,
      );
      return call();
    }
  }

  /// "Share again" from the "File ready" fallback.
  Future<void> shareAgain(AppL10n l10n) async {
    if (state.phase != DataExportPhase.ready || _paths.isEmpty) return;
    await _share(l10n);
  }

  Future<void> _share(AppL10n l10n) async {
    state = const DataExportState(DataExportPhase.sharing);
    ExportShareOutcome outcome;
    try {
      outcome = await ref
          .read(exportSharerProvider)
          .share(_paths, subject: l10n.privacySummaryTitle);
    } on Object {
      outcome = ExportShareOutcome.unavailable;
    }
    if (outcome == ExportShareOutcome.shared) {
      await _deleteFiles();
      state = const DataExportState(DataExportPhase.shared);
    } else {
      state = const DataExportState(DataExportPhase.ready);
    }
  }

  /// Leaves the preparing state; the in-flight page is ignored and no
  /// further page is asked. The calls are idempotent, so a later start
  /// replays the export for free.
  void cancel() {
    _generation++;
    _assembly = null;
    state = const DataExportState(DataExportPhase.intro);
  }

  /// The user is done with the files ("Done", or the sheet closes).
  Future<void> finish() => _deleteFiles();

  Future<void> _deleteFiles() async {
    _paths = const <String>[];
    await _files.deleteAll();
  }
}

final dataExportControllerProvider =
    AutoDisposeNotifierProvider<DataExportController, DataExportState>(
      DataExportController.new,
    );
