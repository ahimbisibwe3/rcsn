// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

part of 'auth_provider.dart';

/// The steps of [AuthRoleResolution._onAuthStateChanged], in order.
extension AuthRoleSteps on AuthProvider {
  Future<void> _clearSession() async {
    await _staffWatch?.cancel();
    _staffWatch = null;
    await _tutorWatch?.cancel();
    _tutorWatch = null;
    await _applicationWatch?.cancel();
    _applicationWatch = null;
    _application = null;
    _staffAccount = null;
    _tutorAccount = null;
    _resolvedRole = null;
    _awaitingRegistration = false;
    _studentAccount = false;
  }

  /// Staff first, then tutor, then a waiting application.
  Future<void> _findAccount(User user, bool restored) async {
    final staff =
        await _staffRepository.getStaffById(user.uid, cacheFirst: restored);
    if (staff != null) {
      if (staff.isActive) {
        _staffAccount = staff;
        _resolvedRole = staff.role;
        _watchOwnStaff(user.uid);
      } else {
        await _rejectSession(const AccountSuspendedFailure());
      }
    } else {
      final tutor = await _tutorRepository.getTutorById(
        user.uid,
        cacheFirst: restored,
      );
      if (tutor != null) {
        _tutorAccount = tutor;
        _resolvedRole = UserRole.tutor;
        _watchOwnTutor(user.uid);
      } else {
        final application = await _applicationRepository.getById(user.uid);
        if (application != null) {
          _application = application;
          _watchOwnApplication(user.uid);
        }
      }
    }
  }

  Future<void> _settleUnknownAccount(
    User user,
    LoginDoor? door,
    bool viaGoogle,
  ) async {
    // Auth user with no record: sign out and explain, or it loops at login.
    // A Google sign-in while registration is open continues into Create
    // account instead.
    if (_resolvedRole == null && _application == null && _lastError == null) {
      // A student never falls into the staff or tutor flows: the Student
      // door, or an account that already has a student link, goes to the
      // student steps instead.
      if (door == LoginDoor.student || await _hasStudentLink(user.uid)) {
        _studentAccount = true;
      } else if (viaGoogle && await _registrationOpen()) {
        _awaitingRegistration = true;
      } else {
        await _rejectSession(const UnknownFailure(
          'No account found for these credentials. Contact the school '
          'Principal if this is a mistake.',
        ));
      }
    }
  }

  /// A fresh sign-in must come in through its own door: staff and tutors at
  /// the Staff login, students at the Student sign-in. Without this a staff
  /// account signs in through the Student door (and the reverse), because the
  /// account is looked up by what it is, not by where it came in. A restored
  /// session has no door and is left alone.
  Future<void> _enforceDoor(LoginDoor? door) async {
    if (door == null || _lastError != null) return;
    final staffSide = _resolvedRole != null ||
        _application != null ||
        _awaitingRegistration;
    final AppFailure? wrongDoor;
    if (door == LoginDoor.student && staffSide) {
      wrongDoor = const AuthFailure(
        'This is a staff account. Use the Staff login instead.',
      );
    } else if (door == LoginDoor.staff && _studentAccount) {
      wrongDoor = const AuthFailure(
        'This is a student account. Use the Student sign-in instead.',
      );
    } else {
      wrongDoor = null;
    }
    if (wrongDoor == null) return;
    _resolvedRole = null;
    _staffAccount = null;
    _tutorAccount = null;
    _application = null;
    _awaitingRegistration = false;
    _studentAccount = false;
    await _rejectSession(wrongDoor);
  }

  Future<void> _recordDeviceKind(bool restored) async {
    // A fresh sign-in marks this device and account as staff or student,
    // and is refused if either is already the other.
    final kind = _studentAccount
        ? 'student'
        : (_resolvedRole != null ||
                _application != null ||
                _awaitingRegistration)
            ? 'staff'
            : null;
    if (!restored && kind != null) {
      try {
        await _accountLock.record(kind);
      } on AppFailure catch (e) {
        _resolvedRole = null;
        _staffAccount = null;
        _tutorAccount = null;
        _application = null;
        _awaitingRegistration = false;
        _studentAccount = false;
        await _rejectSession(e);
      }
    }
  }
}
