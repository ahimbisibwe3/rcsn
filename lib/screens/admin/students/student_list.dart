part of 'admin_students_screen.dart';

extension _StudentList on _AdminStudentsScreenState {
  Widget _buildStudentList() {
    return StreamBuilder<List<StudentRecord>>(
      stream: _students,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AppLoadingIndicator();
        }
        if (snapshot.hasError) {
          return AppErrorDisplay(
            failure: UnknownFailure(snapshot.error.toString()),
          );
        }

        final all = snapshot.data ?? [];
        final query = _searchController.text.trim().toLowerCase();
        final students = all
            .where((s) =>
                (_showArchived || s.status != StudentStatus.archived) &&
                (s.name.toLowerCase().contains(query) ||
                    s.studentNumber.toLowerCase().contains(query)))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        if (students.isEmpty) {
          // A new student may only have a payment code so far.
          final code = StudentFee.normalizeNumber(query);
          if (StudentFee.numberError(code) == null) {
            return ListView(
              children: [
                const ListTile(title: Text('No registered student matches.')),
                ListTile(
                  leading: const Icon(Icons.badge),
                  title: Text('Bio data for payment code $code'),
                  subtitle: const Text(
                    'For a student with no student number yet',
                  ),
                  onTap: () => _openBio(code, 'Payment code $code'),
                ),
              ],
            );
          }
          return AppEmptyState(
            icon: Icons.badge_outlined,
            title: all.isEmpty
                ? 'No students registered yet'
                : 'No student matches',
            message: all.isEmpty
                ? 'Tap the add-person icon at the top to register one.'
                : 'Check the name or student number.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: students.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final student = students[index];
            return ListTile(
              onTap: () => context.push(
                AppRoutes.registrarStudentDetail,
                extra: student,
              ),
              leading: StudentAvatar(
                studentKey: StudentNumber.bioKey(student.studentNumber),
                name: student.name,
              ),
              title: Text(student.name),
              subtitle: Text(
                '${student.studentNumber} · Year ${student.year}, Sem ${student.semester} '
                '· ${_statusLabel(student.status)}',
              ),
              trailing: PopupMenuButton<Object>(
                onSelected: (choice) {
                  if (choice is StudentStatus) {
                    _changeStatus(student, choice);
                  } else if (choice == 'discipline') {
                    context.push(
                      AppRoutes.registrarDiscipline,
                      extra: student,
                    );
                  } else if (choice == 'placements') {
                    context.push(
                      AppRoutes.registrarPlacements,
                      extra: student,
                    );
                  } else if (choice == 'documents') {
                    context.push(
                      AppRoutes.registrarDocuments,
                      extra: student,
                    );
                  } else if (choice == 'uhpab') {
                    context.push(AppRoutes.registrarUhpab, extra: student);
                  } else {
                    _openBio(
                      StudentNumber.bioKey(student.studentNumber),
                      '${student.name} · ${student.studentNumber}',
                    );
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'bio', child: Text('Bio data')),
                  const PopupMenuItem(
                    value: 'uhpab',
                    child: Text('UHPAB results'),
                  ),
                  if (StaffAccess.of(context).canPrepareDocuments)
                    const PopupMenuItem(
                      value: 'documents',
                      child: Text('Result slip or transcript'),
                    ),
                  const PopupMenuItem(
                    value: 'placements',
                    child: Text('Clinical placements'),
                  ),
                  const PopupMenuItem(
                    value: 'discipline',
                    child: Text('Disciplinary cases'),
                  ),
                  // Only the Registrar sets a student's status.
                  if (StaffAccess.of(context).canSetStudentStatus)
                    for (final status in StudentStatus.values)
                      if (status != student.status)
                        PopupMenuItem(
                          value: status,
                          child: Text(status.action),
                        ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
