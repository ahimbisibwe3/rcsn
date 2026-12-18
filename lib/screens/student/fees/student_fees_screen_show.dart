// ignore_for_file: invalid_use_of_protected_member
part of 'student_fees_screen.dart';

extension _StudentFeesScreenStateShow on _StudentFeesScreenState {
  Future<void> _show() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _fees = null;
      _error = null;
    });
    try {
      final found = widget.lookup
          ? await _service.withAnswers(_code.text, _guardian.text, {
              for (var i = 0; i < 2; i++) _questions[i]!: _answers[i].text,
            })
          : await _service.forStudent(_code.text);
      if (mounted) setState(() => _fees = found);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The same check as the fees, then the circular of the student's class in
  /// its own screen. It counts as one of the day's lookups.
  Future<void> _showCircular() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = widget.lookup
          ? await _circulars.withAnswers(_code.text, _guardian.text, {
              for (var i = 0; i < 2; i++) _questions[i]!: _answers[i].text,
            })
          : await _circulars.forStudent(_code.text);
      if (!mounted) return;
      final fetchFile = widget.lookup
          ? _circulars.fileWithAnswers(_code.text, _guardian.text, {
              for (var i = 0; i < 2; i++) _questions[i]!: _answers[i].text,
            })
          : _circulars.fileForStudent(_code.text);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CircularScreen(view, fetchFile: fetchFile, code: _code.text),
        ),
      );
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
