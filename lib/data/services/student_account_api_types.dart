part of 'student_account_api.dart';

/// The Worker refused or could not do a student-account request. [status] is
/// the HTTP status: 401 a wrong PIN, 403 details that do not match, 409 a
/// number already linked, 429 too many tries. [status] is 0 when the server
/// could not be reached.
class StudentAccountFailure extends AppFailure {
  final int status;
  const StudentAccountFailure(super.message, this.status);

  bool get isOffline => status == 0;
}

class StudentAccountStatus {
  final bool linked;
  final bool pinSet;
  final bool locked;

  /// Claimed, waiting for the Registrar.
  final bool pending;
  final String? rejectionReason;
  const StudentAccountStatus({
    required this.linked,
    required this.pinSet,
    required this.locked,
    this.pending = false,
    this.rejectionReason,
  });
}

typedef PendingClaim = ({String uid, String name, String studentNumber});

/// What the confirm screen shows, with the ticket that proves the details
/// matched. The ticket lasts 10 minutes and is bound to this account.
class ClaimPreview {
  final String name;
  final String studentNumber;
  final String programType;
  final String status;
  final String ticket;
  const ClaimPreview({
    required this.name,
    required this.studentNumber,
    required this.programType,
    required this.status,
    required this.ticket,
  });
}
