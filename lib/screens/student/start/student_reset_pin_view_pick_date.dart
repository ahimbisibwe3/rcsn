part of 'student_reset_pin_view.dart';

extension _StudentResetPinViewStatePickDate on _StudentResetPinViewState {
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 20),
      firstDate: DateTime(1940),
      lastDate: now,
      helpText: 'Your date of birth',
    );
    if (picked != null) {
      _dob.text = '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    await context.read<StudentProvider>().resetPin(
          studentNumber: _number.text,
          fullNames: _names.text,
          dateOfBirth: _dob.text,
          setNumber: int.parse(_set.text.trim()),
          guardian: _guardian.text,
        );
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;
}
