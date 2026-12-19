// ignore_for_file: invalid_use_of_protected_member
part of 'bursar_add_fee_screen.dart';

extension _BursarAddFeeActionsSave on _BursarAddFeeScreenState {
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_track == null || _year == null || _semester == null) {
      setState(() => _error =
          const UnknownFailure('Select the program, year and semester.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // A number already on file stays valid if the format has since changed.
      final number = StudentNumber.normalize(_studentNumber.text);
      if (number.isNotEmpty && number != widget.from?.studentNumber) {
        final mismatch = await StudentNumberRepository().check(number);
        if (mismatch != null) throw UnknownFailure(mismatch);
      }
      // Left blank (e.g. for another semester), existing names are kept.
      final names = [for (final c in _guardians) c.text];
      final hasNames = names.any((n) => n.trim().isNotEmpty);
      final String id;
      try {
        id = await FeeRepository().create(
          paymentNumber: _number.text,
          studentNumber: _studentNumber.text,
          name: _name.text,
          programType: _track!,
          year: _year!,
          semester: _semester!,
          tuition: parseUgx(_tuition.text)!,
          broughtForward: _known ? 0 : (parseUgx(_brought.text) ?? 0),
        );
      } on SentForApproval {
        // The names are proposed as well, then the notice is shown.
        if (hasNames) {
          try {
            await FeeRepository().setGuardians(_number.text, names);
          } on SentForApproval {
            // Expected.
          }
        }
        rethrow;
      }
      if (hasNames) {
        try {
          await FeeRepository().setGuardians(_number.text, names);
        } on AppFailure {
          // Saved; detail screen asks for missing names.
        }
      }
      if (mounted) {
        context.pushReplacement(AppRoutes.bursarRecord, extra: id);
      }
    } on SentForApproval catch (e) {
      // Queued, not an error: leave the form, so it cannot be sent twice.
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
        if (context.canPop()) context.pop();
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
