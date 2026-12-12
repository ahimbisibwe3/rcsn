// ignore_for_file: invalid_use_of_protected_member

part of 'coursework_screen.dart';

extension _CourseworkForm on _CourseworkScreenState {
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
        // Locked while marks are unsaved; dimmed so the list doesn't jump.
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
          onChanged: _busy
              ? null
              : (id) => _loadClass(units.firstWhere((s) => s.id == id)),
        );
      },
    );
  }

  Widget _buildRow(CourseworkRow row) {
    final marks = row.marks;
    final saved = row.saved;
    final status = row.isChanged
        ? 'Not saved'
        : saved?.statusLabel ?? 'No marks yet';
    return Card(
      key: ValueKey(row.studentNumber),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text('${row.studentNumber} · $status'),
                    ],
                  ),
                ),
                if (_canEdit && (saved?.published ?? false))
                  IconButton(
                    icon: const Icon(Icons.undo),
                    tooltip: 'Recall this result',
                    onPressed: _busy ? null : () => _recall([row]),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final part in kCourseworkParts)
                    SizedBox(
                      // Two fields across on a phone, more on wider screens.
                      width: constraints.maxWidth < 480
                          ? (constraints.maxWidth - 8) / 2
                          : 140,
                      child: TextField(
                        controller: row.fields[part.key],
                        enabled: _canEdit && !_busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: '${part.shortLabel} /${part.max}',
                          errorText: row.errorFor(part),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Total ${CourseworkMarks.format(marks.total)} / $kCourseworkMax'
              '${marks.isRetake ? ' · Retake' : ''}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: marks.isRetake
                    ? Theme.of(context).colorScheme.error
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
