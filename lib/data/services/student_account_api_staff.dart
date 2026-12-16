part of 'student_account_api.dart';

extension StudentAccountStaffCalls on StudentAccountApi {
  /// Registrar or Principal level: requests waiting for a decision.
  Future<List<StudentClaimRequest>> waitingRequests() async {
    final data = await _send('GET', '/student/claim/requests');
    return [
      for (final row in data['requests'] as List)
        StudentClaimRequest.fromJson((row as Map).cast<String, dynamic>()),
    ];
  }

  /// Registrar or Principal level: approve (links the account) or reject.
  Future<void> decideRequest({
    required String id,
    required bool approve,
    String reason = '',
  }) async {
    await _send(
      'POST',
      '/student/claim/requests/decide',
      body: {
        'uid': id,
        'decision': approve ? 'approve' : 'reject',
        if (!approve) 'reason': reason,
      },
    );
  }

  /// Director or Principal. Empty lists mean every student.
  Future<void> sendStudentNotice({
    required String requestId,
    required String title,
    required String body,
    required List<String> programmes,
    required List<int> years,
  }) async {
    await _send('POST', '/student/notices', body: {
      'requestId': requestId,
      'title': title,
      'body': body,
      'programmes': programmes,
      'years': years,
    });
  }

  /// Accounts waiting to be verified. Registrar or Principal level.
  Future<List<PendingClaim>> pendingClaims() async {
    final data = await _send('GET', '/student/claims');
    return [
      for (final c in data['claims'] as List)
        (
          uid: c['uid'] as String,
          name: (c['name'] as String?) ?? '',
          studentNumber: (c['studentNumber'] as String?) ?? '',
        ),
    ];
  }

  Future<void> decideClaim(String uid, {required bool approve, String reason = ''}) async {
    await _send('POST', '/student/claims/decide',
        body: {'uid': uid, 'approve': approve, 'reason': reason});
  }

  /// Registrar or Principal level.
  Future<void> unlink(String studentNumber) async {
    await _send('POST', '/student/unlink',
        body: {'studentNumber': studentNumber});
  }

  /// Registrar or Principal level.
  Future<void> relink(String studentNumber, String newStudentNumber) async {
    await _send('POST', '/student/relink', body: {
      'studentNumber': studentNumber,
      'newStudentNumber': newStudentNumber,
    });
  }

  Future<void> resetDevice(String deviceCode) async {
    await _send('POST', '/account/kind/reset',
        body: {'deviceCode': deviceCode});
  }
}
