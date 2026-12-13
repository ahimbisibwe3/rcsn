import 'dart:async';

import 'notification_api.dart';

/// Tells the Worker that something now waits for a decision, or has had one,
/// so the people concerned get a notice and a push outside the app.
///
/// It never blocks or fails the save it follows: the request is already
/// stored and shows on the home card either way, so a failed call only means
/// no push this time.
class ApprovalAlerts {
  const ApprovalAlerts._();

  /// An assistant or the Deputy saved a request; its senior is told.
  static void requestSubmitted(String actionId) =>
      _tell('request_submitted', actionId);

  /// A senior decided a request; the requester gets a push.
  static void requestDecided(String actionId) =>
      _tell('request_decided', actionId);

  /// An applicant's email is confirmed (or they applied again); the Principal
  /// and the Deputy are told. [uid] is the applicant's own.
  static void applicationWaiting(String uid) =>
      _tell('application_waiting', uid);

  static void _tell(String event, String id) {
    unawaited(() async {
      NotificationApi? api;
      try {
        api = NotificationApi();
        await api.approvalEvent(event: event, id: id);
      } catch (_) {
        // Best effort: see the class note.
      } finally {
        api?.close();
      }
    }());
  }
}
