// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'student_provider.dart';

extension StudentProviderStage on StudentProvider {
  StudentStage get stage => _stage;

  AppFailure? get lastError => _lastError;

  /// The details to confirm, while [stage] is [StudentStage.confirm].
  ClaimPreview? get preview => _preview;

  /// A request is running; disable the buttons.
  bool get isBusy => _busy;

  /// Five wrong PINs in a row lock the account for 15 minutes.
  bool get isLocked => _locked;

  /// Waiting for the Registrar; [stage] stays [StudentStage.welcome].
  bool get isAwaitingVerification => _pending;

  String? get rejectionReason => _rejectionReason;

  /// True until the first answer about who is signed in; show loading.
  bool get isRestoring => _isRestoring;

  /// Signed in as a student and not yet through every step.
  bool get isStudentAccount => _stage != StudentStage.signedOut;

  StudentRecord? get currentStudent => _currentStudent;

  bool get hasActiveSession => _currentStudent != null;

  /// Linked, PIN checked, and enrolled. Check this, not just [hasActiveSession].
  bool get isUsableSession =>
      _stage == StudentStage.active &&
      _currentStudent != null &&
      _currentStudent!.isEnrolled;

  /// Follows the sign-in. Call once; the listener is removed on dispose.
  void bindTo(AuthProvider auth) {
    _auth?.removeListener(_onAuthChanged);
    _auth = auth;
    auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  void _onAuthChanged() {
    final auth = _auth;
    if (auth == null) return;
    syncAccount(
      uid: auth.firebaseUser?.uid,
      isStudentAccount: auth.isStudentAccount,
      // A guardian's token has no email to verify.
      emailVerified:
          auth.isGuardian || (auth.firebaseUser?.emailVerified ?? true),
      resolving: auth.isResolving,
      guardianOfId: auth.guardianOfId,
    );
  }

  /// Goes back to the PIN screen when the PIN session runs out while the app
  /// is open.
  Future<void> _watchExpiry(int run) async {
    int? until;
    try {
      until = await _pinUntil();
    } catch (_) {
      return;
    }
    if (run != _run || until == null) return;
    _expiry?.cancel();
    final left = until - _nowSeconds;
    _expiry = Timer(Duration(seconds: left > 0 ? left : 0), () {
      if (_stage != StudentStage.active) return;
      _currentStudent = null;
      _show(StudentStage.enterPin);
    });
  }

  void _reset() {
    _expiry?.cancel();
    _run++;
    _uid = null;
    _guardianOfId = null;
    _emailVerified = true;
    _stage = StudentStage.signedOut;
    _currentStudent = null;
    _preview = null;
    _lastError = null;
    _locked = false;
    _pending = false;
    _rejectionReason = null;
    _busy = false;
    _isRestoring = false;
    notifyListeners();
  }
}
