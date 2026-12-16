// ignore_for_file: invalid_use_of_protected_member
part of 'change_pin_dialog.dart';

extension _ChangePinDialogStateSubmit on _ChangePinDialogState {
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final student = context.read<StudentProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await _auth.reauthenticate(password: _password.text);
      if (!signedIn) {
        // The Google picker was closed.
        if (mounted) setState(() => _busy = false);
        return;
      }
      final changed = await student.changePin(_pin.text);
      if (!mounted) return;
      if (changed) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _busy = false;
        _error = student.lastError;
      });
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }
}
