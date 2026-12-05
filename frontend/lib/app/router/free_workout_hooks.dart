import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/free_workout.dart';
import '../../features/paywall/application/premium_providers.dart';
import '../../features/paywall/presentation/paywall_sheet.dart';
import 'routes.dart';

/// A tap on a Premium (locked) free-workout listing (ADR-0009 §5: the lock
/// and the paywall instead of "Start"). The router supplies it to the
/// Discover list so `features/catalog` never imports the paywall.
///
/// A caller whose Premium is effective opens the preview and may start it;
/// everyone else sees SP1's paywall, worded for a workout (UX1).
/// `start_free_workout` stays the authority (`ENTITLEMENT_REQUIRED`).
void openPaywallForFreeWorkout(
  BuildContext context,
  WidgetRef ref,
  FreeWorkoutListing listing,
) {
  if (ref.read(premiumStateProvider).isPremium) {
    unawaited(
      context.push(
        AzmRoutes.freeWorkoutPreviewLocation(listing.workoutReleaseId),
      ),
    );
    return;
  }
  unawaited(showPaywall(context, ref, origin: PaywallOrigin.workout));
}
