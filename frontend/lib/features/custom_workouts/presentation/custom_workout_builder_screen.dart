import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart' show TargetKind;
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_dialog.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../workout/domain/workout_edits.dart' show TargetEditRange;
import '../../workout/presentation/workout_labels.dart';
import '../../workout/presentation/workout_media.dart';
import '../application/custom_workout_builder.dart';
import '../application/custom_workouts_controller.dart';
import 'custom_add_exercises_sheet.dart';
import 'custom_workouts_screen.dart' show customWorkoutSummary;

// ---------------------------------------------------------------------------
// CW1b (RFC-0008 §D.3, §D.6–§D.8): the builder. Never captured in 1.8.0, so
// it follows the functional wireframe on `core/ui` components and RP1b's
// tokens: the name with a pencil, the summary, one row per item (drag
// handle, figure, name, target chip, trash), "Add exercises", the rest row,
// the soft hints and the Save pill.
// ---------------------------------------------------------------------------

class CustomWorkoutBuilderScreen extends ConsumerStatefulWidget {
  const CustomWorkoutBuilderScreen({super.key, this.customWorkoutId});

  /// Null creates a new definition.
  final String? customWorkoutId;

  @override
  ConsumerState<CustomWorkoutBuilderScreen> createState() =>
      _CustomWorkoutBuilderScreenState();
}

class _CustomWorkoutBuilderScreenState
    extends ConsumerState<CustomWorkoutBuilderScreen> {
  CustomWorkoutDraft? _draft;
  CustomWorkoutDraft? _initial;
  bool _missing = false;
  bool _saving = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  Future<void> _load() async {
    final l10n = AppL10n.of(context);
    final id = widget.customWorkoutId;
    List<CustomWorkout> existing;
    try {
      existing = (await ref.read(customWorkoutsControllerProvider.future))
          .workouts;
    } on Object {
      existing = const <CustomWorkout>[];
    }
    if (!mounted) return;
    if (id == null) {
      final draft = CustomWorkoutDraft.create(
        id: ClientIds.newId(),
        name: defaultCustomWorkoutName(
          existing.map((workout) => workout.name),
          l10n.cw1b2DefaultName,
        ),
      );
      setState(() => _draft = _initial = draft);
      // §D.3: creating opens the add sheet at once.
      await _addExercises();
      return;
    }
    final workout = existing.where((workout) => workout.id == id).firstOrNull;
    if (workout == null) {
      setState(() => _missing = true);
      return;
    }
    final draft = CustomWorkoutDraft.fromWorkout(
      workout,
      listed: await _listedIds(),
    );
    if (!mounted) return;
    setState(() => _draft = _initial = draft);
  }

  Future<Set<String>?> _listedIds() async {
    try {
      final library = await ref.read(
        customLibraryProvider(ref.read(activeContentLocaleProvider)).future,
      );
      return <String>{for (final entry in library.entries) entry.exerciseId};
    } on Object {
      return null;
    }
  }

  bool get _dirty {
    final draft = _draft;
    final initial = _initial;
    return draft != null && initial != null && !draft.sameContentAs(initial);
  }

  void _update(CustomWorkoutDraft next) => setState(() => _draft = next);

  CustomLibraryView? get _library => ref
      .read(customLibraryProvider(ref.read(activeContentLocaleProvider)))
      .valueOrNull;

  Future<void> _addExercises() async {
    final chosen = await showCustomAddExercisesSheet(context);
    final draft = _draft;
    final library = _library;
    if (!mounted || chosen.isEmpty || draft == null || library == null) return;
    var key = draft.nextKey;
    final room = CustomWorkoutLimits.maxItems - draft.items.length;
    _update(
      draft.copyWith(
        items: <CustomDraftItem>[
          ...draft.items,
          for (final exerciseId in chosen.take(room < 0 ? 0 : room))
            if (library.byExerciseId(exerciseId) case final entry?)
              CustomDraftItem(
                key: key++,
                exerciseId: exerciseId,
                targetKind: entry.defaultTargetKind,
                targetValue: entry.defaultTarget,
              ),
        ],
      ),
    );
  }

  void _move(int from, int to) {
    final draft = _draft!;
    final items = <CustomDraftItem>[...draft.items];
    final item = items.removeAt(from);
    items.insert(to.clamp(0, items.length), item);
    _update(draft.copyWith(items: items));
  }

  void _remove(CustomDraftItem item, String name) {
    final draft = _draft!;
    final index = draft.items.indexWhere((row) => row.key == item.key);
    if (index < 0) return;
    _update(
      draft.copyWith(items: <CustomDraftItem>[...draft.items]..removeAt(index)),
    );
    final l10n = AppL10n.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('custom-undo-snackbar'),
          content: Text(l10n.cw1bRemoved(name)),
          action: SnackBarAction(
            label: l10n.cw1bUndo,
            onPressed: () {
              final current = _draft;
              if (!mounted || current == null) return;
              final items = <CustomDraftItem>[...current.items];
              items.insert(index.clamp(0, items.length), item);
              _update(current.copyWith(items: items));
            },
          ),
        ),
      );
  }

  Future<void> _editTarget(
    CustomDraftItem item,
    CustomLibraryEntry? entry,
  ) async {
    final result = await showAzmBottomSheet<(TargetKind, int)>(
      context: context,
      builder: (_) => _TargetSheet(
        title: entry == null
            ? AppL10n.of(context).cw1bUnavailable
            : displayExerciseName(entry.release.displayName),
        kind: item.targetKind,
        value: item.targetValue,
        defaultFor: (kind) => entry?.defaultFor(kind) ?? item.targetValue,
      ),
    );
    final draft = _draft;
    if (result == null || draft == null || !mounted) return;
    _update(
      draft.copyWith(
        items: <CustomDraftItem>[
          for (final row in draft.items)
            row.key == item.key
                ? row.copyWith(targetKind: result.$1, targetValue: result.$2)
                : row,
        ],
      ),
    );
  }

  Future<void> _editRest() async {
    final draft = _draft!;
    final value = await showAzmBottomSheet<int>(
      context: context,
      builder: (_) => _RestSheet(value: draft.restSeconds),
    );
    if (value == null || !mounted) return;
    _update(_draft!.copyWith(restSeconds: value));
  }

  Future<void> _rename() async {
    final l10n = AppL10n.of(context);
    final name = await showAzmDialog<String>(
      context: context,
      builder: (dialogContext) => _RenameDialog(initial: _draft!.name),
    );
    if (name == null || !mounted) return;
    final normalized = CustomWorkoutLimits.normalizedName(name);
    if (normalized == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.cw1bNameInvalid)));
      return;
    }
    if (_nameTaken(normalized)) {
      _showNameTaken(normalized);
      return;
    }
    _update(_draft!.copyWith(name: normalized));
  }

  /// REA4 C42: another of the user's definitions already has [name].
  bool _nameTaken(String name) => customNameTaken(
    name,
    ref.read(customWorkoutsControllerProvider).valueOrNull?.workouts ??
        const <CustomWorkout>[],
    ownId: _draft?.id,
  );

  void _showNameTaken(String name) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('custom-name-taken'),
          content: Text(AppL10n.of(context).cw1b2NameTaken(name)),
        ),
      );
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving || !draft.canSave) return;
    // C42: refused before the safety sheet and the network.
    if (_nameTaken(draft.name)) {
      _showNameTaken(draft.name.trim());
      return;
    }
    final controller = ref.read(customWorkoutsControllerProvider.notifier);
    if (!await controller.safetyAcknowledged()) {
      if (!mounted) return;
      final acknowledged = await showAzmBottomSheet<bool>(
        context: context,
        builder: (_) => const _SafetySheet(),
      );
      if (acknowledged != true || !mounted) return;
      await controller.acknowledgeSafety();
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final outcome = await saveCustomDraft(ref.read(backendProvider), draft);
    if (!mounted) return;
    setState(() => _saving = false);
    await _handle(outcome);
  }

  Future<void> _handle(CustomSaveOutcome outcome) async {
    final l10n = AppL10n.of(context);
    // A new answer replaces the message of the previous one.
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    switch (outcome) {
      case CustomSaveSucceeded(:final workout):
        await ref
            .read(customWorkoutsControllerProvider.notifier)
            .applySaved(workout);
        if (!mounted) return;
        _leaving = true;
        final opened = widget.customWorkoutId;
        if (opened != null && opened != workout.id) {
          // "Save as new" (CW1b-2): the preview behind this page shows the
          // definition that was deleted; show the new one instead.
          context.go(AzmRoutes.customWorkoutPreviewLocation(workout.id));
        } else {
          context.pop();
        }
      case CustomSaveConflict(:final currentRevision):
        final keepMine = await _choose(
          key: 'custom-conflict',
          title: l10n.cw1bConflictTitle,
          primary: l10n.cw1bKeepMine,
          secondary: l10n.cw1bLoadLatest,
        );
        if (!mounted || keepMine == null) return;
        if (keepMine) {
          _update(_draft!.copyWith(baseRevision: currentRevision));
          await _save();
        } else {
          await _loadLatest();
        }
      case CustomSaveDeletedElsewhere():
        final saveAsNew = await _choose(
          key: 'custom-not-found',
          title: l10n.cw1bNotFoundTitle,
          primary: l10n.cw1bSaveAsNew,
          secondary: l10n.cw1bCancel,
        );
        if (!mounted || saveAsNew != true) return;
        await ref
            .read(customWorkoutsControllerProvider.notifier)
            .forget(_draft!.id);
        if (!mounted) return;
        _update(
          _draft!.copyWith(id: ClientIds.newId(), clearBaseRevision: true),
        );
        await _save();
      case CustomSaveUnavailable(:final index):
        final draft = _draft!;
        if (index != null && index >= 0 && index < draft.items.length) {
          _update(
            draft.copyWith(
              items: <CustomDraftItem>[
                for (final (position, row) in draft.items.indexed)
                  position == index ? row.copyWith(unavailable: true) : row,
              ],
            ),
          );
        }
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.cw1bUnavailableMessage)),
        );
      case CustomSaveLimitReached():
        messenger.showSnackBar(
          SnackBar(
            key: const Key('custom-limit-snackbar'),
            content: Text(l10n.cw1bLimitNote),
          ),
        );
      case CustomSaveFailed(:final failure):
        messenger.showSnackBar(
          SnackBar(
            key: const Key('custom-save-failed'),
            content: Text(
              failure.kind == AzmErrorKind.network
                  ? l10n.cw1bSaveFailed
                  : failure.localizedMessage(l10n),
            ),
            action: SnackBarAction(
              label: l10n.actionRetry,
              onPressed: () => unawaited(_save()),
            ),
          ),
        );
    }
  }

  /// "Load latest": the server's definition replaces the draft.
  Future<void> _loadLatest() async {
    final id = _draft!.id;
    final controller = ref.read(customWorkoutsControllerProvider.notifier);
    try {
      await controller.refresh();
    } on Object {
      // The list shows its own error.
    }
    final latest = ref
        .read(customWorkoutsControllerProvider)
        .valueOrNull
        ?.byId(id);
    if (!mounted) return;
    if (latest == null) {
      setState(() => _missing = true);
      return;
    }
    final draft = CustomWorkoutDraft.fromWorkout(
      latest,
      listed: await _listedIds(),
    );
    if (!mounted) return;
    setState(() => _draft = _initial = draft);
  }

  /// A two-choice dialog: true for [primary], false for [secondary], null
  /// when dismissed.
  Future<bool?> _choose({
    required String key,
    required String title,
    required String primary,
    required String secondary,
  }) => showAzmDialog<bool>(
    context: context,
    builder: (dialogContext) => AzmDialog(
      key: Key(key),
      title: title,
      primaryLabel: primary,
      primaryKey: Key('$key-primary'),
      onPrimary: () => Navigator.of(dialogContext).pop(true),
      secondaryLabel: secondary,
      secondaryKey: Key('$key-secondary'),
      onSecondary: () => Navigator.of(dialogContext).pop(false),
    ),
  );

  Future<void> _confirmLeave() async {
    final l10n = AppL10n.of(context);
    final discard = await _choose(
      key: 'custom-discard',
      title: l10n.cw1bDiscardTitle,
      primary: l10n.cw1bKeepEditing,
      secondary: l10n.cw1bDiscard,
    );
    if (discard == false && mounted) {
      _leaving = true;
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final draft = _draft;
    final locale = ref.watch(activeContentLocaleProvider);
    final library = ref.watch(customLibraryProvider(locale)).valueOrNull;
    final offline =
        (ref.watch(customWorkoutsControllerProvider).valueOrNull?.offline ??
            false) ||
        (library?.offline ?? false);

    if (_missing) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: AzmStateView(
            key: const Key('custom-builder-missing'),
            icon: Icons.search_off,
            title: l10n.cw1bNotFound,
            message: '',
            primaryActionLabel: l10n.cw1bListTitle,
            onPrimaryAction: () => context.pop(),
          ),
        ),
      );
    }
    if (draft == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: CircularProgressIndicator(key: Key('custom-builder-loading')),
        ),
      );
    }

    final hints = library == null
        ? const CustomBuilderHints(addWarmup: false, long: false)
        : CustomBuilderHints.of(draft, library.entries);
    final full = draft.items.length >= CustomWorkoutLimits.maxItems;

    return PopScope(
      canPop: _leaving || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmLeave());
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Semantics(
            header: true,
            child: Text(
              draft.name,
              key: const Key('custom-builder-name'),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          actions: <Widget>[
            IconButton(
              key: const Key('custom-builder-rename'),
              tooltip: l10n.cw1bRename,
              icon: const Icon(Icons.edit_outlined),
              onPressed: _rename,
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: <Widget>[
              if (offline)
                Container(
                  key: const Key('custom-builder-offline'),
                  width: double.infinity,
                  color: surfaces.surfaceMuted,
                  padding: const EdgeInsets.all(AzmTokens.spaceSmMd),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.wifi_off, color: surfaces.mutedText),
                      const SizedBox(width: AzmTokens.spaceSmMd),
                      Expanded(child: Text(l10n.cw1bOfflineBanner)),
                    ],
                  ),
                ),
              Expanded(
                child: CustomScrollView(
                  key: const Key('custom-builder'),
                  slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Text(
                          customWorkoutSummary(
                            l10n,
                            draft.items.length,
                            draft.estimatedSeconds,
                          ),
                          key: const Key('custom-builder-summary'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: surfaces.mutedText,
                          ),
                        ),
                      ),
                    ),
                    if (hints.addWarmup)
                      _HintSliver(
                        key: const Key('custom-hint-warmup'),
                        text: l10n.cw1bHintWarmup,
                      ),
                    if (hints.long)
                      _HintSliver(
                        key: const Key('custom-hint-long'),
                        text: l10n.cw1bHintLong,
                      ),
                    if (draft.items.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(AzmTokens.spaceLg),
                          child: Text(
                            l10n.cw1bBuilderEmpty,
                            key: const Key('custom-builder-empty'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverReorderableList(
                        itemCount: draft.items.length,
                        onReorderItem: _move,
                        itemBuilder: (context, index) {
                          final item = draft.items[index];
                          final entry = library?.byExerciseId(item.exerciseId);
                          return _ItemRow(
                            key: ValueKey<int>(item.key),
                            index: index,
                            count: draft.items.length,
                            item: item,
                            entry: entry,
                            onTarget: () => _editTarget(item, entry),
                            onRemove: (name) => _remove(item, name),
                            onMove: _move,
                          );
                        },
                      ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: AzmSecondaryButton(
                          key: const Key('custom-builder-add'),
                          label: l10n.cw1bAddExercises,
                          icon: Icons.add,
                          onPressed: offline || full ? null : _addExercises,
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: ListTile(
                        key: const Key('custom-builder-rest'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        leading: const Icon(Icons.timer_outlined),
                        title: Text(l10n.cw1bRest),
                        trailing: Text(
                          l10n.cw1bSeconds(draft.restSeconds),
                          style: theme.textTheme.titleMedium,
                        ),
                        onTap: _editRest,
                      ),
                    ),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AzmTokens.spaceLg),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // The Save pill sits in the bottom bar, so a snackbar (undo, a save
        // failure) rises above it instead of covering it.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: _saving
                ? Semantics(
                    label: l10n.cw1bSaving,
                    child: const SizedBox(
                      height: AzmTokens.buttonHeight,
                      child: Center(
                        child: CircularProgressIndicator(
                          key: Key('custom-builder-saving'),
                        ),
                      ),
                    ),
                  )
                : AzmPrimaryButton(
                    key: const Key('custom-builder-save'),
                    label: l10n.cw1bSave,
                    onPressed: draft.canSave && !offline ? _save : null,
                  ),
          ),
        ),
      ),
    );
  }
}

class _HintSliver extends StatelessWidget {
  const _HintSliver({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.all(AzmTokens.spaceSmMd),
        decoration: BoxDecoration(
          color: surfaces.surfaceMuted,
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.info_outline, color: surfaces.accent),
            const SizedBox(width: AzmTokens.spaceSm),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}

/// One builder row: the drag handle, the 56 dp figure, the name (or "No
/// longer available" in the danger colour), the target chip and the trash.
/// TalkBack gets "Move up" / "Move down" custom actions (§D.6).
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.index,
    required this.count,
    required this.item,
    required this.entry,
    required this.onTarget,
    required this.onRemove,
    required this.onMove,
    super.key,
  });

  final int index;
  final int count;
  final CustomDraftItem item;
  final CustomLibraryEntry? entry;
  final VoidCallback onTarget;
  final void Function(String name) onRemove;
  final void Function(int from, int to) onMove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final name = entry == null
        ? l10n.cw1bUnavailable
        : displayExerciseName(entry!.release.displayName);
    final target = customTargetLabel(item.targetKind, item.targetValue);
    final unavailable = item.unavailable || entry == null;
    return Semantics(
      key: Key('custom-row-${item.key}'),
      container: true,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        if (index > 0)
          CustomSemanticsAction(label: l10n.cw1bMoveUp): () =>
              onMove(index, index - 1),
        if (index < count - 1)
          CustomSemanticsAction(label: l10n.cw1bMoveDown): () =>
              onMove(index, index + 1),
      },
      child: Material(
        color: surfaces.card,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 4, 6),
          child: Row(
            children: <Widget>[
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: l10n.cw1bReorder,
                  child: SizedBox.square(
                    dimension: AzmTokens.minTapTarget,
                    child: Icon(
                      Icons.drag_indicator,
                      color: surfaces.mutedText,
                    ),
                  ),
                ),
              ),
              SizedBox.square(
                dimension: 56,
                child: WorkoutExerciseMedia(
                  exercise: entry?.release,
                  padding: const EdgeInsets.all(AzmTokens.spaceXs),
                ),
              ),
              const SizedBox(width: AzmTokens.spaceSmMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(name, style: theme.textTheme.titleSmall),
                    if (unavailable && entry != null)
                      Text(
                        l10n.cw1bUnavailable,
                        key: Key('custom-row-unavailable-${item.key}'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    // Under the name, so a long name keeps the row's width
                    // at 200 % text (the chip beside it squeezed the name to
                    // a word a line).
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        button: true,
                        label: l10n.cw1bEditTarget(name),
                        value: target,
                        excludeSemantics: true,
                        child: ActionChip(
                          key: Key('custom-row-target-${item.key}'),
                          label: Text(target, textDirection: TextDirection.ltr),
                          onPressed: onTarget,
                          shape: const StadiumBorder(),
                          backgroundColor: surfaces.surfaceMuted,
                          side: BorderSide.none,
                          labelStyle: theme.textTheme.titleSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('custom-row-remove-${item.key}'),
                tooltip: l10n.cw1bRemoveExercise(name),
                icon: const Icon(Icons.delete_outline),
                onPressed: () => onRemove(name),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A −/value/+ stepper (`TargetEditRange`'s grid).
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        IconButton.filledTonal(
          key: const Key('custom-stepper-decrease'),
          tooltip: l10n.cw1bDecrease,
          icon: const Icon(Icons.remove),
          onPressed: onDecrease,
        ),
        SizedBox(
          width: 120,
          child: Text(
            label,
            key: const Key('custom-stepper-value'),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        IconButton.filledTonal(
          key: const Key('custom-stepper-increase'),
          tooltip: l10n.cw1bIncrease,
          icon: const Icon(Icons.add),
          onPressed: onIncrease,
        ),
      ],
    );
  }
}

/// §D.6: reps 1–100 by 1, seconds 5–600 by 5, with a reps/seconds switch
/// whose starting value is the entry's default for the other kind.
class _TargetSheet extends StatefulWidget {
  const _TargetSheet({
    required this.title,
    required this.kind,
    required this.value,
    required this.defaultFor,
  });

  final String title;
  final TargetKind kind;
  final int value;
  final int Function(TargetKind kind) defaultFor;

  @override
  State<_TargetSheet> createState() => _TargetSheetState();
}

class _TargetSheetState extends State<_TargetSheet> {
  late TargetKind _kind = widget.kind;
  late int _value = widget.value;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final range = TargetEditRange.forKind(_kind)!;
    return AzmBottomSheetScaffold(
      title: widget.title,
      bodyKey: const Key('custom-target-sheet'),
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Center(
          child: SegmentedButton<TargetKind>(
            key: const Key('custom-target-kind'),
            segments: <ButtonSegment<TargetKind>>[
              ButtonSegment<TargetKind>(
                value: TargetKind.reps,
                label: Text(l10n.cw1bTargetReps),
              ),
              ButtonSegment<TargetKind>(
                value: TargetKind.duration,
                label: Text(l10n.cw1bTargetSeconds),
              ),
            ],
            selected: <TargetKind>{_kind},
            onSelectionChanged: (selection) => setState(() {
              final next = selection.single;
              if (next == _kind) return;
              _kind = next;
              _value = TargetEditRange.forKind(next)!
                  .clamp(widget.defaultFor(next));
            }),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        _Stepper(
          label: customTargetLabel(_kind, _value),
          onDecrease: range.canDecrease(_value)
              ? () => setState(() => _value = range.decrease(_value))
              : null,
          onIncrease: range.canIncrease(_value)
              ? () => setState(() => _value = range.increase(_value))
              : null,
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        AzmPrimaryButton(
          key: const Key('custom-target-done'),
          label: l10n.cw1bDone,
          onPressed: () => Navigator.of(context).pop((_kind, _value)),
        ),
      ],
    );
  }
}

/// "Rest between exercises": 0–180 s by 5 (§D.6).
class _RestSheet extends StatefulWidget {
  const _RestSheet({required this.value});

  final int value;

  @override
  State<_RestSheet> createState() => _RestSheetState();
}

class _RestSheetState extends State<_RestSheet> {
  late int _value = widget.value;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    const step = CustomWorkoutLimits.restStepSeconds;
    return AzmBottomSheetScaffold(
      title: l10n.cw1bRest,
      bodyKey: const Key('custom-rest-sheet'),
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceMd),
        _Stepper(
          label: l10n.cw1bSeconds(_value),
          onDecrease: _value > CustomWorkoutLimits.minRestSeconds
              ? () => setState(
                  () => _value = (_value - step).clamp(
                    CustomWorkoutLimits.minRestSeconds,
                    CustomWorkoutLimits.maxRestSeconds,
                  ),
                )
              : null,
          onIncrease: _value < CustomWorkoutLimits.maxRestSeconds
              ? () => setState(
                  () => _value = (_value + step).clamp(
                    CustomWorkoutLimits.minRestSeconds,
                    CustomWorkoutLimits.maxRestSeconds,
                  ),
                )
              : null,
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        AzmPrimaryButton(
          key: const Key('custom-rest-done'),
          label: l10n.cw1bDone,
          onPressed: () => Navigator.of(context).pop(_value),
        ),
      ],
    );
  }
}

/// §B.5: shown once per account on this phone, before the first save.
class _SafetySheet extends StatelessWidget {
  const _SafetySheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AzmBottomSheetScaffold(
      title: l10n.cw1bSafetyTitle,
      bodyKey: const Key('custom-safety-sheet'),
      children: <Widget>[
        Text(l10n.cw1bSafetyBody, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: AzmTokens.spaceLg),
        AzmPrimaryButton(
          key: const Key('custom-safety-ack'),
          label: l10n.cw1bSafetyAck,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _submitted = false;

  void _submit() {
    // Never finalize an IME's unfinished composition from a button press.
    if (!_controller.value.composing.isCollapsed) return;
    final name = CustomWorkoutLimits.normalizedName(_controller.text);
    if (name == null) {
      setState(() => _submitted = true);
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final count = value.text.trim().runes.length;
        final invalid = CustomWorkoutLimits.normalizedName(value.text) == null;
        return AzmDialog(
          key: const Key('custom-rename-dialog'),
          title: l10n.cw1bRename,
          content: TextField(
            key: const Key('custom-rename-field'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            // No formatter: rejecting/truncating a cluster can corrupt a name
            // or an IME composition. Count the same scalars as validation.
            decoration: InputDecoration(
              labelText: l10n.cw1bNameLabel,
              counterText: '$count/${CustomWorkoutLimits.maxNameLength}',
              errorText:
                  invalid &&
                      (_submitted || count > CustomWorkoutLimits.maxNameLength)
                  ? l10n.cw1bNameInvalid
                  : null,
            ),
            onEditingComplete: () {},
            onSubmitted: (_) => _submit(),
          ),
          primaryLabel: l10n.cw1bSave,
          primaryKey: const Key('custom-rename-save'),
          onPrimary: _submit,
          secondaryLabel: l10n.cw1bCancel,
          onSecondary: () => Navigator.of(context).pop(),
        );
      },
    );
  }
}
