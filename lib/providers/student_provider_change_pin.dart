// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'student_provider.dart';

extension StudentProviderChangePin on StudentProvider {
  /// Settings: a new PIN. The caller has just signed in again (see
  /// [AuthService.reauthenticate]); the server refuses otherwise. Returns
  /// whether it worked, with the reason in [lastError] if not.
  Future<bool> changePin(String newPin) async {
    var ok = false;
    await _guarded(() async {
      await _refreshToken();
      await _api.setPin(newPin);
      await _refreshToken();
      ok = true;
    });
    return ok;
  }

  /// Sets or changes the username (the Worker checks the shape, that it is
  /// free and the 30-day gap). True when saved.
  Future<bool> setUsername(String username) async {
    var ok = false;
    await _guarded(() async {
      await _api.setUsername(username);
      ok = true;
    });
    return ok;
  }

  /// The email link was used: carry on.
  Future<bool> checkEmailVerified() async {
    var ok = false;
    await _guarded(() async {
      ok = await _refreshEmailVerified();
      if (ok) {
        _emailVerified = true;
        await _resolve();
      }
    });
    return ok;
  }

  Future<void> resendVerification() => _guarded(_sendVerification);

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  /// Ends the PIN session on the server so the next sign-in asks for the PIN.
  /// Best effort: offline, the claim runs out by itself within 12 hours.
  Future<void> endPinSession() async {
    try {
      await _api.endSession();
    } catch (_) {}
  }

  /// Sign out of the student account on this phone (Settings, borrowed phones).
  Future<void> clearSession() async {
    await endPinSession();
    await _auth?.signOut();
  }

  Future<void> _guarded(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await action();
    } on AppFailure catch (e) {
      _lastError = e;
    } catch (_) {
      _lastError = const UnknownFailure('Something went wrong. Try again.');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
