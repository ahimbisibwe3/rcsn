// ignore_for_file: invalid_use_of_protected_member

part of 'bursar_add_fee_screen.dart';

extension _BursarAddFeeFields on _BursarAddFeeScreenState {
  List<Widget> _formFields() {
    return [
      AppTextField(
        controller: _studentNumber,
        label: 'Student number (leave empty if not yet given)',
        validator: (v) =>
            (v ?? '').trim().isEmpty ? null : StudentNumber.basicError(v!),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _busy ? null : _find,
        icon: const Icon(Icons.search),
        label: const Text('Find student'),
      ),
      if (_lookupNote != null) Text(_lookupNote!),
      const SizedBox(height: 12),
      AppTextField(
        controller: _name,
        label: 'Full name',
        validator: (v) {
          final length = (v ?? '').trim().length;
          return length < 2 || length > 100 ? 'Enter the full name' : null;
        },
      ),
      const SizedBox(height: 12),
      AcademicStructurePicker(
        key: ValueKey(_pickerVersion),
        initialTrack: _track,
        initialYear: _year,
        initialSemester: _semester,
        onChanged: (track, year, semester) {
          _track = track;
          _year = year;
          _semester = semester;
          _fillTuition();
        },
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _number,
        label: 'Payment code',
        validator: (v) => StudentFee.numberError(v ?? ''),
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _tuition,
        label: 'Semester tuition (UGX)',
        keyboardType: TextInputType.number,
        validator: (v) => (parseUgx(v ?? '') ?? 0) > 0
            ? null
            : 'Enter the tuition in shillings',
      ),
      for (var i = 0; i < 2; i++) ...[
        const SizedBox(height: 12),
        AppTextField(
          controller: _guardians[i],
          label: i == 0
              ? 'Parent or guardian full names'
              : 'Second parent or guardian (optional)',
          validator: (v) =>
              (v ?? '').trim().length > 100 ? 'At most 100 characters' : null,
        ),
      ],
      if (_error != null) AppInlineError(failure: _error!),
      const SizedBox(height: 20),
      FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
    ];
  }
}
