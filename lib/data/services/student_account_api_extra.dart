part of 'student_account_api.dart';

extension StudentAccountExtraCalls on StudentAccountApi {
  /// The details did not match: asks the Registrar to check them. The
  /// Registrar decides after confirming the student's identity outside the app.
  Future<void> requestVerification({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
  }) async {
    await _send(
      'POST',
      '/student/claim/request',
      body: {
        'studentNumber': studentNumber,
        'fullNames': fullNames,
        'dateOfBirth': dateOfBirth,
      },
    );
  }

  /// This account's own request: waiting, rejected (with the reason) or none.
  Future<ClaimRequestState> requestState() async {
    final data = await _send('GET', '/student/claim/request');
    return ClaimRequestState(
      data['status'] as String? ?? 'none',
      data['reason'] as String? ?? '',
    );
  }

  /// Forgotten PIN: all five details must match. A match removes the PIN.
  Future<void> resetPin({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
    required int setNumber,
    required String guardian,
  }) async {
    await _send('POST', '/student/pin/reset', body: {
      'studentNumber': studentNumber,
      'fullNames': fullNames,
      'dateOfBirth': dateOfBirth,
      'setNumber': setNumber,
      'guardian': guardian,
    });
  }

  /// The signed-in student's notices, newest first.
  Future<List<Map<String, dynamic>>> studentNotices() async {
    final data = await _send('GET', '/student/notices');
    return (data['notices'] as List).cast<Map<String, dynamic>>();
  }

  /// Asked before an account exists, so no token is sent.
  Future<void> checkKind({required String deviceId, required String kind}) async {
    await _send('POST', '/account/kind/check',
        body: {'deviceId': deviceId, 'kind': kind}, signedIn: false);
  }

  Future<void> recordKind({required String deviceId, required String kind}) async {
    await _send('POST', '/account/kind',
        body: {'deviceId': deviceId, 'kind': kind});
  }
}
