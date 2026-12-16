part of 'student_provider.dart';

extension StudentProviderAskRegistrar on StudentProvider {
  /// The details did not match: asks the Registrar to check them. The student
  /// then waits; the Registrar decides.
  Future<void> askRegistrar({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
  }) async {
    await _guarded(() async {
      await _api.requestVerification(
        studentNumber: studentNumber.trim(),
        fullNames: fullNames.trim(),
        dateOfBirth: dateOfBirth,
      );
      _show(StudentStage.awaitingRegistrar);
    });
  }

  /// Accept: ties the number to this account, then the PIN is next.
  Future<void> acceptClaim() async {
    final preview = _preview;
    if (preview == null) return;
    await _guarded(() async {
      await _api.acceptClaim(preview.ticket);
      _preview = null;
      _pending = true;
      _rejectionReason = null;
      _show(StudentStage.welcome);
    });
  }

  /// The first PIN. Signs the student in for this session.
  Future<void> setPin(String pin) async {
    final run = _run;
    await _guarded(() async {
      await _api.setPin(pin);
      await _refreshToken();
      await _enter(run);
    });
  }

  /// A later sign-in: Google or email, then the PIN.
  Future<void> submitPin(String pin) async {
    final run = _run;
    await _guarded(() async {
      try {
        await _api.verifyPin(pin);
      } on StudentAccountFailure catch (e) {
        if (e.status == 429) _locked = true;
        rethrow;
      }
      _locked = false;
      await _refreshToken();
      await _enter(run);
    });
  }

  void startPinReset() {
    if (_stage != StudentStage.enterPin) return;
    _show(StudentStage.resetPin);
  }

  void cancelPinReset() {
    if (_stage != StudentStage.resetPin) return;
    _show(StudentStage.enterPin);
  }

  /// All five details must match; then a new PIN is set.
  Future<void> resetPin({
    required String studentNumber,
    required String fullNames,
    required String dateOfBirth,
    required int setNumber,
    required String guardian,
  }) =>
      _guarded(() async {
        await _api.resetPin(
          studentNumber: studentNumber.trim(),
          fullNames: fullNames.trim(),
          dateOfBirth: dateOfBirth,
          setNumber: setNumber,
          guardian: guardian.trim(),
        );
        await _refreshToken();
        _locked = false;
        _show(StudentStage.setPin);
      });
}
