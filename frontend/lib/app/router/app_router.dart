import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/deeplinks/azm_deep_links.dart';
import '../../core/ui/foundation_page.dart';
import '../../features/auth/application/session_controller.dart';
import '../../features/auth/presentation/auth_confirm_screen.dart';
import '../../features/auth/presentation/auth_reset_screen.dart';
import '../../features/auth/presentation/auth_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/catalog/presentation/exercise_screens.dart';
import '../../features/catalog/presentation/free_workout_screens.dart';
import '../../features/custom_workouts/presentation/custom_workout_builder_screen.dart';
import '../../features/custom_workouts/presentation/custom_workout_preview_screen.dart';
import '../../features/custom_workouts/presentation/custom_workouts_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/launch/presentation/launch_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/privacy/presentation/privacy_data_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/settings_screens.dart';
import '../../features/programs/presentation/program_screens.dart';
import '../../features/progress/presentation/progress_screens.dart';
import '../../features/reminders/presentation/reminder_screens.dart';
import '../../features/workout/application/active_workout_controller.dart';
import '../../features/workout/presentation/workout_screens.dart';
import '../l10n/app_localizations.dart';
import '../state/reminder_triggers.dart';
import 'app_shell.dart';
import 'free_workout_hooks.dart';
import 'routes.dart';
import 'save_progress_prompt.dart';

/// The app router.
///
/// It implements the navigation map of `docs/design/UI_CONTRACT.md`, including
/// the two gates that map to product decisions:
///
/// - D-015, narrowed by D-029: a device with no session at all cannot browse
///   the catalog, so every route outside launch, welcome and auth requires a
///   session. A guest has one;
/// - onboarding must complete before the app shell opens.
///
/// The emailed confirmation and password-reset links reach these routes
/// through `auth_deep_link_listener.dart`, which parses the incoming
/// `com.azm.fit://auth/*` URI and carries GoTrue's `error_code` across as a
/// query parameter.
final routerProvider = Provider<GoRouter>((ref) {
  // DR3 (PARITY-AUDIT-2 X6): pushed pages sit on the root navigator, above
  // the shell. Every route nested under a tab lands here, as does every page
  // a tab pushes imperatively (`Navigator.of(context, rootNavigator: true)`),
  // so the bottom bar shows on the four tab roots only. One key per router:
  // a test may build several.
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'azm-root');
  final refreshListenable = _RouterRefresh(ref);
  ref.onDispose(refreshListenable.dispose);
  // Lives as long as the router: the shell that shows the prompt is not
  // mounted while the summary is on screen (`save_progress_prompt.dart`).
  watchCompletedGuestWorkouts(ref);
  // SR6/RFC-0002: local reminders reconcile on start, resume, completion,
  // language change and sign-out (`app/state/reminder_triggers.dart`).
  watchReminderTriggers(ref);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AzmRoutes.launchPath,
    refreshListenable: refreshListenable,
    debugLogDiagnostics: false,
    redirect: (context, state) => _redirect(ref, state),
    routes: <RouteBase>[
      GoRoute(
        path: AzmRoutes.launchPath,
        name: AzmRoutes.launchName,
        builder: (context, state) => const LaunchScreen(),
      ),
      GoRoute(
        path: AzmRoutes.welcomePath,
        name: AzmRoutes.welcomeName,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AzmRoutes.authPath,
        name: AzmRoutes.authName,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AzmRoutes.authConfirmPath,
        name: AzmRoutes.authConfirmName,
        builder: (context, state) => AuthConfirmScreen(
          errorCode: state.uri.queryParameters[AzmDeepLinks.errorCodeParameter],
        ),
      ),
      GoRoute(
        path: AzmRoutes.authResetPath,
        name: AzmRoutes.authResetName,
        builder: (context, state) => AuthResetScreen(
          errorCode: state.uri.queryParameters[AzmDeepLinks.errorCodeParameter],
        ),
      ),
      GoRoute(
        path: AzmRoutes.onboardingPath,
        name: AzmRoutes.onboardingName,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AzmRoutes.workoutPath,
        name: AzmRoutes.workoutName,
        builder: (context, state) {
          final releaseId =
              state.uri.queryParameters[AzmRoutes.workoutReleaseParameter];
          if (releaseId != null) {
            return FreeWorkoutPreviewScreen(workoutReleaseId: releaseId);
          }
          return WorkoutPreviewScreen(
            programDayId:
                state.uri.queryParameters[AzmRoutes.workoutDayParameter],
          );
        },
        routes: <RouteBase>[
          GoRoute(
            path: AzmRoutes.workoutPlayerPath,
            name: AzmRoutes.workoutPlayerName,
            builder: (context, state) => const WorkoutPlayerScreen(),
          ),
          GoRoute(
            path: AzmRoutes.workoutSummaryPath,
            name: AzmRoutes.workoutSummaryName,
            builder: (context, state) => const WorkoutSummaryScreen(),
          ),
        ],
      ),
      GoRoute(
        path: AzmRoutes.customWorkoutsPath,
        name: AzmRoutes.customWorkoutsName,
        builder: (context, state) => const CustomWorkoutsScreen(),
        routes: <RouteBase>[
          GoRoute(
            path: AzmRoutes.customWorkoutEditPath,
            name: AzmRoutes.customWorkoutEditName,
            builder: (context, state) => CustomWorkoutBuilderScreen(
              customWorkoutId:
                  state.uri.queryParameters[AzmRoutes.customWorkoutIdParameter],
            ),
          ),
          GoRoute(
            path: AzmRoutes.customWorkoutPreviewPath,
            name: AzmRoutes.customWorkoutPreviewName,
            builder: (context, state) => CustomWorkoutPreviewScreen(
              customWorkoutId:
                  state.uri.queryParameters[AzmRoutes.customWorkoutIdParameter],
            ),
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(state: state, child: child),
        routes: <RouteBase>[
          GoRoute(
            path: AzmRoutes.homePath,
            name: AzmRoutes.homeName,
            builder: (context, state) => const HomeScreen(),
            routes: <RouteBase>[
              // DR15: a pushed list covers the shell while retaining Home.
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.homeChallengesPath,
                builder: (context, state) => const ProgramCatalogScreen(),
              ),
            ],
          ),
          GoRoute(
            path: AzmRoutes.exercisesPath,
            name: AzmRoutes.exercisesName,
            builder: (context, state) => const ExerciseCatalogScreen(),
            routes: <RouteBase>[
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.freeWorkoutsPath,
                name: AzmRoutes.freeWorkoutsName,
                builder: (context, state) => const FreeWorkoutListScreen(
                  onLockedTap: openPaywallForFreeWorkout,
                ),
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.exerciseDetailPath,
                name: AzmRoutes.exerciseDetailName,
                builder: (context, state) => ExerciseDetailScreen(
                  exerciseReleaseId: state.pathParameters['exerciseReleaseId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: AzmRoutes.programsPath,
            name: AzmRoutes.programsName,
            builder: (context, state) => const ProgramCatalogScreen(),
            routes: <RouteBase>[
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.programDetailPath,
                name: AzmRoutes.programDetailName,
                builder: (context, state) => ProgramDetailScreen(
                  programReleaseId: state.pathParameters['programReleaseId']!,
                ),
                routes: <RouteBase>[
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: AzmRoutes.programSchedulePath,
                    name: AzmRoutes.programScheduleName,
                    builder: (context, state) => ProgramScheduleScreen(
                      programReleaseId:
                          state.pathParameters['programReleaseId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AzmRoutes.progressPath,
            name: AzmRoutes.progressName,
            builder: (context, state) => const ProgressScreen(),
            routes: <RouteBase>[
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.historyPath,
                name: AzmRoutes.historyName,
                builder: (context, state) => HistoryScreen(
                  showDone: state.uri.queryParameters.containsKey(
                    AzmRoutes.historyAfterWorkoutParameter,
                  ),
                ),
              ),
            ],
          ),
          GoRoute(
            path: AzmRoutes.profilePath,
            name: AzmRoutes.profileName,
            builder: (context, state) => const ProfileScreen(),
            routes: <RouteBase>[
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profileLanguagePath,
                name: AzmRoutes.profileLanguageName,
                builder: (context, state) => const LanguageScreen(),
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profilePrivacyPath,
                name: AzmRoutes.profilePrivacyName,
                builder: (context, state) => const PrivacyDataScreen(),
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profileAboutPath,
                name: AzmRoutes.profileAboutName,
                builder: (context, state) => const AboutScreen(),
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profileAccountPath,
                name: AzmRoutes.profileAccountName,
                builder: (context, state) => const AccountScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: AzmRoutes.profileAccountDeletePath,
                    name: AzmRoutes.profileAccountDeleteName,
                    builder: (context, state) => const DeleteDataScreen(),
                  ),
                ],
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profileWeeklyGoalPath,
                name: AzmRoutes.profileWeeklyGoalName,
                builder: (context, state) => const WeeklyGoalScreen(),
              ),
              GoRoute(
                parentNavigatorKey: rootNavigatorKey,
                path: AzmRoutes.profileRemindersPath,
                name: AzmRoutes.profileRemindersName,
                builder: (context, state) => const RemindersScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: AzmRoutes.reminderExplainPath,
                    name: AzmRoutes.reminderExplainName,
                    builder: (context, state) => const ReminderExplainScreen(),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: AzmRoutes.reminderEditPath,
                    name: AzmRoutes.reminderEditName,
                    builder: (context, state) => ReminderEditorScreen(
                      reminderId: state
                          .uri
                          .queryParameters[AzmRoutes.reminderIdParameter],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => FoundationPage(
      title: AppL10n.of(context).screenNotFound,
      routePath: state.uri.toString(),
    ),
  );
});

String? _redirect(Ref ref, GoRouterState state) {
  final session = ref.read(sessionControllerProvider);
  final location = state.matchedLocation;

  final atLaunch = location == AzmRoutes.launchPath;
  final atAuth = location == AzmRoutes.authPath;
  final atWelcome = location == AzmRoutes.welcomePath;
  final atOnboarding = location == AzmRoutes.onboardingPath;

  // The emailed confirmation/reset links must open regardless of session
  // status — including for an already signed-in user who opens a stale
  // link on a second device.
  final requestedPath = state.uri.path;
  if (requestedPath == AzmRoutes.authConfirmPath ||
      requestedPath == AzmRoutes.authResetPath) {
    return null;
  }

  // Session unknown or unreachable: hold on the launch screen, which owns the
  // loading and restore-failure states.
  if (session.status == SessionStatus.restoring ||
      session.status == SessionStatus.restoreFailed) {
    return atLaunch ? null : AzmRoutes.launchPath;
  }

  // D-015/D-029: no catalog without a session; a new device starts on
  // "before you start", a returning user may go on to sign in.
  if (!session.isSignedIn) {
    return atAuth || atWelcome ? null : AzmRoutes.welcomePath;
  }

  if (!session.isOnboarded) {
    return atOnboarding ? null : AzmRoutes.onboardingPath;
  }

  // Signed in and onboarded: launch, welcome, auth and onboarding are all
  // behind us.
  if (atLaunch || atWelcome || atAuth || atOnboarding) {
    final workout = ref.read(activeWorkoutControllerProvider);
    if (workout != null && workout.isRunning) {
      // "Resume active workout?" in the navigation map. The player screen owns
      // the resume/abandon choice; the router only makes it reachable.
      return '${AzmRoutes.workoutPath}/${AzmRoutes.workoutPlayerPath}';
    }
    return AzmRoutes.homePath;
  }

  return null;
}

/// Rebuilds the router whenever a state the redirect reads changes.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    _subscriptions = <ProviderSubscription<Object?>>[
      ref.listen<AppSession>(
        sessionControllerProvider,
        (_, _) => notifyListeners(),
      ),
      ref.listen<ActiveWorkout?>(
        activeWorkoutControllerProvider,
        (_, _) => notifyListeners(),
      ),
    ];
  }

  late final List<ProviderSubscription<Object?>> _subscriptions;

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.close();
    }
    super.dispose();
  }
}
