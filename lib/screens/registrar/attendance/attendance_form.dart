// ignore_for_file: invalid_use_of_protected_member

part of 'attendance_screen.dart';

extension _AttendanceForm on _AttendanceScreenState {
  Widget _buildHeader() {
    return Column(
      key: const ValueKey('header'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_canEdit)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'View only. The Registrar and assistants make changes here.',
            ),
          ),
        // Locked while there are unsaved values, which a change would lose.
        IgnorePointer(
          ignoring: _dirty || _busy,
          child: Opacity(
            opacity: _dirty ? 0.5 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AcademicStructurePicker(
                  initialTrack: _track,
                  initialYear: _year,
                  initialSemester: _semester,
                  onChanged: (track, year, semester) => setState(() {
                    if (track != _track) {
                      _subjects = track == null
                          ? null
                          : StructureRepository()
                              .watchSubjectsForTrack(track)
                              .first;
                    }
                    _track = track;
                    _year = year;
                    _semester = semester;
                    _subject = null;
                    _clearRows();
                  }),
                ),
                const SizedBox(height: 12),
                if (_year != null && _semester != null) _buildSubjectPicker(),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[
          AppInlineError(failure: _error!),
          OutlinedButton(
            onPressed: () => _loadClass(_subject!),
            child: const Text('Try again'),
          ),
        ] else if (_subject != null && _rows == null)
          const AppLoadingIndicator()
        else if (_rows?.isEmpty ?? false)
          const Text('No active students in this class.'),
      ],
    );
  }

  Widget _buildSubjectPicker() {
    return FutureBuilder<List<Subject>>(
      key: ValueKey(_track),
      future: _subjects,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Could not load the course units.');
        }
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final units = [
          for (final s in snapshot.data!)
            if (s.year == _year && s.semester == _semester) s,
        ]..sort((a, b) => a.name.compareTo(b.name));
        if (units.isEmpty) {
          return const Text(
            'No course units for this class. Add them in Academic Structure.',
          );
        }
        final selected = units.any((s) => s.id == _subject?.id)
            ? _subject!.id
            : null;
        return DropdownButtonFormField<String>(
          key: ValueKey('$_year-$_semester-$selected'),
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Course unit'),
          items: [
            for (final unit in units)
              DropdownMenuItem(
                value: unit.id,
                child: Text(unit.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (id) => _loadClass(units.firstWhere((s) => s.id == id)),
        );
      },
    );
  }

  Widget _buildRow(AttendanceRow row) {
    final percent = row.percent;
    final low = percent != null && percent < kAttendanceMinimum;
    return Padding(
      key: ValueKey(row.studentNumber),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('${row.studentNumber}${row.isChanged ? ' · Not saved' : ''}'),
                if (low)
                  Text(
                    'Below ${kAttendanceMinimum.toInt()}%',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: TextField(
              controller: row.field,
              enabled: _canEdit && !_busy,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Percent',
                suffixText: '%',
                errorText: row.error,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }
}
