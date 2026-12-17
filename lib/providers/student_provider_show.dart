// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
part of 'student_provider.dart';

extension StudentProviderShow on StudentProvider {
  void _show(StudentStage stage, {AppFailure? error}) {
    _stage = stage;
    _lastError = error;
    _isRestoring = false;
    notifyListeners();
  }

  int get _nowSeconds => _now().millisecondsSinceEpoch ~/ 1000;

  Future<bool> _pinStillGood() async {
    try {
      return (await _pinUntil() ?? 0) > _nowSeconds;
    } catch (_) {
      return false;
    }
  }

  /// Where does this account stand? Asks the server, then picks the step.
  Future<void> _resolve() async {
    final run = ++_run;
    _preview = null;
    _currentStudent = null;
    _show(StudentStage.checking);
    if (!_emailVerified) {
      _show(StudentStage.verifyEmail);
      return;
    }
    try {
      final status = await _api.status();
      if (run != _run) return;
      _locked = status.locked;
      _pending = status.pending;
      _rejectionReason = status.rejectionReason;
      if (!status.linked) {
        final request = await _requestState();
        if (run != _run) return;
        if (request.isPending) {
          _show(StudentStage.awaitingRegistrar);
        } else if (request.isRejected) {
          _show(
            StudentStage.claim,
            error: UnknownFailure(
              'The Registrar could not verify your details'
              '${request.reason.isEmpty ? '' : ': ${request.reason}'}. '
              'Check them and try again, or visit the Registrar.',
            ),
          );
        } else {
          _show(StudentStage.welcome);
        }
      } else if (!status.pinSet) {
        _show(StudentStage.setPin);
      } else if (await _pinStillGood()) {
        await _enter(run);
      } else {
        _show(StudentStage.enterPin);
      }
    } on StudentAccountFailure catch (e) {
      if (run != _run) return;
      // No connection: a PIN session still in force and a link saved on the
      // phone are enough to open what is saved here.
      if (e.isOffline && await _pinStillGood()) {
        await _enter(run, cacheFirst: true);
        return;
      }
      _show(StudentStage.error, error: e);
    } catch (e) {
      if (run != _run) return;
      _show(StudentStage.error, error: _failure(e));
    }
  }

  /// A failed lookup must not block the student: they just see Welcome.
  Future<ClaimRequestState> _requestState() async {
    try {
      return await _api.requestState();
    } catch (_) {
      return const ClaimRequestState('none');
    }
  }

  AppFailure _failure(Object e) => e is AppFailure
      ? e
      : const UnknownFailure('Something went wrong. Try again.');
}
