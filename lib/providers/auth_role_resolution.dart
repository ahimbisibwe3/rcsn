// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

part of 'auth_provider.dart';

extension AuthRoleResolution on AuthProvider {
  Future<void> _onAuthStateChanged(User? user) async {
    _firebaseUser = user;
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

    if (user == null) {
      _lastError = _errorAfterSignOut;
      _errorAfterSignOut = null;
      notifyListeners();
      return;
    }

    // Registering: the application is still being written. Resolve once the
    // registration finishes, or this would sign the new person out.
    if (_registering) return;

    _lastError = null;
    _isResolving = true;
    notifyListeners();

    try {
      // Take the door before any await so it can't leak.
      final door = _selectedDoor;
      _selectedDoor = null;
      final viaGoogle = _viaGoogle;
      _viaGoogle = false;

      // No door means the app restored an earlier session.
      final restored = door == null;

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

      // Back as the person whose records were marked for clearing: keep them.
      if (_resolvedRole != null) await LocalDataCleaner.afterSignIn(user.uid);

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
            'No account found for these credentials. If you believe this '
            'is a mistake, contact the school Principal.',
          ));
        }
      }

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
    } catch (e) {
      // Surface unexpected errors; offline with nothing saved is not a fault.
      _lastError = e is AppFailure
          ? e
          : e is FirebaseException && e.code == 'unavailable'
              ? const UnknownFailure(
                  'You are offline and nothing is saved on this phone yet. '
                  'Connect to the internet once to continue.',
                )
              : UnknownFailure(e.toString());
    } finally {
      _isResolving = false;
      notifyListeners();
    }
  }

  void _watchOwnStaff(String uid) {
    _staffWatch = _staffRepository.watchStaffById(uid).listen((latest) {
      if (latest == null || _staffAccount == null || _staffAccount!.id != uid) {
        return;
      }
      if (!latest.isActive) {
        _rejectSession(const AccountSuspendedFailure());
        return;
      }
      _staffAccount = latest;
      notifyListeners();
    }, onError: (_) {});
  }

  /// Live own record: approval lets a pending tutor in at once, and a removed
  /// record (a rejected registration) ends the session.
  void _watchOwnTutor(String uid) {
    _tutorWatch = _tutorRepository.watchTutorById(uid).listen((latest) {
      if (_tutorAccount == null || _tutorAccount!.id != uid) return;
      if (latest == null) {
        _rejectSession(const UnknownFailure(
          'This registration was not approved. Contact the school Principal.',
        ));
        return;
      }
      _tutorAccount = latest;
      notifyListeners();
    }, onError: (_) {});
  }

  /// Live own application: approval (the application goes) lets the person in
  /// by resolving again; a change such as a rejection shows at once.
  void _watchOwnApplication(String uid) {
    _applicationWatch = _applicationRepository.watchById(uid).listen((latest) {
      if (_application == null || _application!.id != uid) return;
      if (latest == null) {
        _onAuthStateChanged(_firebaseUser);
        return;
      }
      _application = latest;
      notifyListeners();
    }, onError: (_) {});
  }

  Future<void> _rejectSession(AppFailure failure) async {
    _errorAfterSignOut = failure;
    _lastError = failure;
    await _authService.signOut();
  }
}
