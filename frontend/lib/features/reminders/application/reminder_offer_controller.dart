import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../paywall/application/paywall_offer_controller.dart';
import '../domain/reminder.dart';
import 'reminders_controller.dart';

/// RFC-0002 §8 and criterion 5 (SR6b): the post-workout reminder offer.
///
/// SP1b's [PaywallOfferController] asks this gate once per confirmed
/// `complete` summary, after the store review (SR5) had its turn, so the
/// order review > reminder offer > paywall offer (SP1b-D01) holds without
/// this class reading the review itself.
///
/// The rule is SR6's [shouldOfferReminder] (SR6-D02): from the second
/// confirmed completed workout, counted once per `clientSessionId`, once
/// per install. The offer is marked shown the moment it appears, so a kill
/// never shows it twice; "Not now" only hides it. Every unknown fails
/// closed: an unread or unreadable reminder document, or a "shown" flag
/// that could not be saved, means no offer (SR6b-D02).
///
/// The state is the `clientSessionId` of the summary showing the card, or
/// null.
class ReminderOfferController extends Notifier<String?>
    implements PostWorkoutReminderOfferGate {
  final Set<String> _decided = <String>{};

  @override
  String? build() => null;

  @override
  Future<bool> claimsSummary(String clientSessionId) async {
    if (state == clientSessionId) return true;
    if (!_decided.add(clientSessionId)) return false;
    final reminders = ref.read(remindersControllerProvider.notifier);
    await reminders.start();
    // The app-level trigger counts this completion too; the controller
    // counts a session once, whichever call comes first.
    await reminders.recordCompletion(clientSessionId);
    final current = ref.read(remindersControllerProvider);
    if (current.status != RemindersStatus.ready || current.unreadable) {
      return false;
    }
    // SR6b-D03: someone who already set a reminder in Settings needs no
    // offer; the paywall offer may take the summary instead.
    if (current.reminders.isNotEmpty) return false;
    if (!shouldOfferReminder(current.document)) return false;
    if (!await reminders.markOfferShown()) return false;
    state = clientSessionId;
    return true;
  }

  /// "Not now", or "Pick a time" on its way to the explanation. The offer
  /// was already marked shown, so it never comes back.
  void dismiss() => state = null;
}

final reminderOfferControllerProvider =
    NotifierProvider<ReminderOfferController, String?>(
      ReminderOfferController.new,
    );
