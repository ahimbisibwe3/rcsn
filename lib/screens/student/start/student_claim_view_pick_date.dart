part of 'student_claim_view.dart';

extension _StudentClaimViewStatePickDate on _StudentClaimViewState {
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
    await context.read<StudentProvider>().submitClaim(
          studentNumber: _number.text,
          fullNames: _names.text,
          dateOfBirth: _dob.text,
        );
  }

  Future<void> _askRegistrar() async {
    if (!_formKey.currentState!.validate()) return;
    await context.read<StudentProvider>().askRegistrar(
          studentNumber: _number.text,
          fullNames: _names.text,
          dateOfBirth: _dob.text,
        );
  }
}
