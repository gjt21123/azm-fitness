import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/ui/azm_state_view.dart';
import '../application/exercise_catalog_controller.dart';
import 'discover_screen.dart';
import 'free_workout_screens.dart';

/// Discover's search glyph (p087; RP4b): a search field over the free
/// workouts, matched on the title as typed, in the list page's rows; the
/// reference's "no results" state (p015) when nothing matches. The tag
/// browse of p012–p014 belongs to Home's search (RP2b, RP4b-D04).
class DiscoverSearchScreen extends ConsumerStatefulWidget {
  const DiscoverSearchScreen({super.key});

  @override
  ConsumerState<DiscoverSearchScreen> createState() =>
      _DiscoverSearchScreenState();
}

class _DiscoverSearchScreenState extends ConsumerState<DiscoverSearchScreen> {
  final TextEditingController _query = TextEditingController();

  static final OutlineInputBorder _pill = OutlineInputBorder(
    borderRadius: BorderRadius.circular(24),
    borderSide: BorderSide.none,
  );

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final locale = ref.watch(activeContentLocaleProvider);
    final listings = ref.watch(freeWorkoutListingsProvider(locale));

    final Widget body;
    if (listings.hasError) {
      body = FreeWorkoutFailureView(
        error: listings.error,
        onRetry: () => ref.invalidate(freeWorkoutListingsProvider(locale)),
      );
    } else if (!listings.hasValue) {
      body = const SingleChildScrollView(child: AzmSkeleton());
    } else {
      body = _results(context, openFreeWorkouts(ref, listings.requireValue));
    }

    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsetsDirectional.only(end: 16),
          // p012: the grey rounded field.
          child: TextField(
            key: const Key('discover-search-field'),
            controller: _query,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l10n.rp4bSearchHint,
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: surfaces.surfaceMuted,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              // Every state draws the same borderless pill (the theme's
              // underline would show otherwise).
              border: _pill,
              enabledBorder: _pill,
              focusedBorder: _pill,
            ),
          ),
        ),
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _results(BuildContext context, List<FreeWorkoutListing> all) {
    final l10n = AppL10n.of(context);
    final query = _query.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? all
        : all
              .where((row) => row.title.toLowerCase().contains(query))
              .toList(growable: false);
    if (matches.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Semantics(
            liveRegion: true,
            child: AzmStateView(
              key: const Key('discover-search-empty'),
              icon: Icons.search_off,
              title: l10n.rp4bSearchNoResultsTitle,
              message: l10n.rp4bSearchNoResultsTip,
            ),
          ),
        ),
      );
    }
    return ListView(
      key: const Key('discover-search-results'),
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: <Widget>[
        for (final row in matches)
          DiscoverListRow(
            tapKey: Key('discover-search-${row.slug}'),
            listing: row,
            onTap: () => context.push(
              AzmRoutes.freeWorkoutPreviewLocation(row.workoutReleaseId),
            ),
          ),
      ],
    );
  }
}
