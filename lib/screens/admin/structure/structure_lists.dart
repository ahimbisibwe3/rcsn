// ignore_for_file: invalid_use_of_protected_member

part of 'admin_structure_screen.dart';

extension _StructureLists on _AdminStructureScreenState {
  Widget _buildSubjectList() {
    final track = _selectedTrack;
    if (track == null) {
      return const AppEmptyState(
        icon: Icons.account_tree_outlined,
        title: 'Select a track',
        message: 'Choose a track above to see its existing subjects.',
      );
    }

    return StreamBuilder<List<Subject>>(
      key: ValueKey(track),
      stream: _subjects,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoadingIndicator();
        }
        if (snapshot.hasError) {
          return AppErrorDisplay(
            failure: UnknownFailure(snapshot.error.toString()),
          );
        }

        final year = _selectedYear;
        final semester = _selectedSemester;
        final subjects = [
          for (final s in snapshot.data ?? <Subject>[])
            if ((year == null || s.year == year) &&
                (semester == null || s.semester == semester))
              s,
        ]..sort((a, b) {
            if (a.year != b.year) return a.year - b.year;
            if (a.semester != b.semester) return a.semester - b.semester;
            return a.name.compareTo(b.name);
          });

        // Whole track, so a moved unit isn't offered again.
        final all = [
          for (final s in snapshot.data ?? <Subject>[])
            (id: s.id, name: s.name),
        ];
        final missing = year == null || semester == null
            ? <CourseUnit>[]
            : [
                for (final unit in standardUnits(track, year, semester))
                  if (!hasUnit(track, unit, all)) unit,
              ];

        // The Registrar and his assistants edit. The Principal and Deputy view.
        // Deleting goes through the Trash, so stays the Registrar's.
        final canEdit = StaffAccess.of(context).canEditStructure;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canEdit && missing.isNotEmpty) ..._buildStandardUnits(missing),
            if (subjects.isEmpty && missing.isEmpty)
              const AppEmptyState(
                icon: Icons.inbox_outlined,
                title: 'No subjects yet',
                message: 'Subjects created for this track will appear here.',
              ),
            if (subjects.isNotEmpty) _heading('Subjects added'),
            for (final subject in subjects)
              ListTile(
                title: Text(subject.name),
                subtitle: Text(
                  'Year ${subject.year} · Semester ${subject.semester}'
                  '${subject.topics.isEmpty ? '' : ' · ${subject.topics.length} topic${subject.topics.length == 1 ? '' : 's'}'}',
                ),
                trailing: !canEdit
                    ? null
                    : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.list_alt),
                      tooltip: 'Topics',
                      onPressed: () => _editTopics(subject),
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      tooltip: 'Edit subject',
                      onPressed: () => _editSubject(subject),
                    ),
                    if (StaffAccess.of(context).isRegistrar)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      tooltip: 'Delete subject',
                      onPressed: () => _confirmDeleteSubject(subject),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
