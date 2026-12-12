// ignore_for_file: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

part of 'bursar_add_fee_screen.dart';

extension _BursarAddFeeActions on _BursarAddFeeScreenState {
  /// Fills in the saved tuition of the chosen class, unless one was typed.
  Future<void> _fillTuition() async {
    final track = _track;
    final year = _year;
    final semester = _semester;
    if (_tuition.text != _filled) return;
    // Another class's amount must not stay behind.
    _tuition.text = _filled = '';
    if (track == null || year == null || semester == null) return;
    try {
      final saved =
          await FeeRepository().savedClassTuition(track, year, semester);
      if (saved == null ||
          !mounted ||
          _tuition.text.isNotEmpty ||
          track != _track ||
          year != _year ||
          semester != _semester) {
        return;
      }
      _tuition.text = _filled = saved.toString();
    } on AppFailure {
      // The Bursar can type it.
    }
  }

  Future<void> _find() async {
    final problem = StudentNumber.basicError(_studentNumber.text);
    if (problem != null) {
      setState(() => _error = UnknownFailure(problem));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _lookupNote = null;
    });
    try {
      final student = await StudentRepository().findByStudentNumber(_studentNumber.text);
      final number = await FeeRepository().numberFor(_studentNumber.text);
      if (!mounted) return;
      setState(() {
        if (number != null) _number.text = number;
        if (student == null) {
          _lookupNote = 'Not admitted yet. Enter the details below.';
        } else {
          _name.text = student.name;
          // Another semester keeps the one chosen; only a new record takes
          // the class from the admission record.
          if (widget.from == null) {
            _track = student.programType;
            _year = student.year;
            _semester = student.semester;
            _pickerVersion++;
          }
          _lookupNote = 'Admission record found.';
        }
      });
      _fillTuition();
    } catch (_) {
      if (mounted) {
        setState(() => _error = const UnknownFailure(
            'Could not look up the student. Check your connection.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
