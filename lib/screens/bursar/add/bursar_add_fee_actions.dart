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
}
