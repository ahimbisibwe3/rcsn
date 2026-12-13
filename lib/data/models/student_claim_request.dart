/// Where a student's request for Registrar verification stands.
class ClaimRequestState {
  /// `none`, `pending` or `rejected`.
  final String status;
  final String reason;

  const ClaimRequestState(this.status, [this.reason = '']);

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';
}

/// One waiting request, as the Registrar sees it: what the student typed and
/// what the Worker found when comparing it with the record. The match flags
/// are hints for the Registrar; they never link an account by themselves.
class StudentClaimRequest {
  final String id;
  final String email;
  final String studentNumber;
  final String fullNames;
  final String dateOfBirth;
  final bool found;
  final String recordName;
  final bool nameMatches;
  final bool dobMatches;
  final bool alreadyLinked;

  const StudentClaimRequest({
    required this.id,
    required this.email,
    required this.studentNumber,
    required this.fullNames,
    required this.dateOfBirth,
    required this.found,
    required this.recordName,
    required this.nameMatches,
    required this.dobMatches,
    required this.alreadyLinked,
  });

  factory StudentClaimRequest.fromJson(Map<String, dynamic> json) =>
      StudentClaimRequest(
        id: json['id'] as String,
        email: json['email'] as String? ?? '',
        studentNumber: json['studentNumber'] as String? ?? '',
        fullNames: json['fullNames'] as String? ?? '',
        dateOfBirth: json['dateOfBirth'] as String? ?? '',
        found: json['found'] == true,
        recordName: json['recordName'] as String? ?? '',
        nameMatches: json['nameMatches'] == true,
        dobMatches: json['dobMatches'] == true,
        alreadyLinked: json['alreadyLinked'] == true,
      );
}
