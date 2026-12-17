// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'student_provider.dart';

extension StudentProviderEnter on StudentProvider {
  /// PIN is good: read the link and the student record, then open the app.
  Future<void> _enter(int run, {bool cacheFirst = false}) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final link = await _links.getOwn(uid, cacheFirst: cacheFirst);
      if (run != _run) return;
      if (link == null) {
        // The Registrar unlinked this account: back to the start.
        _show(StudentStage.welcome);
        return;
      }
      final record = await _students.findByStudentNumber(link.studentNumber);
      if (run != _run) return;
      if (record == null) {
        _show(
          StudentStage.error,
          error: const UnknownFailure(
            'Your student record could not be found. Contact the Registrar.',
          ),
        );
        return;
      }
      _currentStudent = record;
      _show(StudentStage.active);
      await _watchExpiry(run);
    } catch (e) {
      if (run != _run) return;
      _show(StudentStage.error, error: _failure(e));
    }
  }

  // ---------------------------------------------------------------- Actions

  void retry() {
    if (_uid != null) _resolve();
  }

  /// Welcome to the form.
  void startClaim() {
    if (_stage != StudentStage.welcome) return;
    _show(StudentStage.claim);
  }

  /// Back to Welcome from the form or the confirm screen. Nothing changes.
  void cancelClaim() {
    if (_stage != StudentStage.claim && _stage != StudentStage.confirm) return;
    _preview = null;
    _show(StudentStage.welcome);
  }

  /// Checks the three details together. A mismatch gives one generic message
  /// that never says which part was wrong.
  Future<void> submitClaim({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
  }) async {
    final formatError = StudentNumber.basicError(studentNumber);
    if (formatError != null) {
      _lastError = UnknownFailure(formatError);
      notifyListeners();
      return;
    }
    await _guarded(() async {
      final preview = await _api.claim(
        studentNumber: studentNumber.trim(),
        fullNames: fullNames.trim(),
        dateOfBirth: dateOfBirth,
      );
      _preview = preview;
      _show(StudentStage.confirm);
    });
  }
}
