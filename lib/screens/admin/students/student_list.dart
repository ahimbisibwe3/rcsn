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
          return _noStudents(all, query);
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: students.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            return _studentTile(context, students[index]);
          },
        );
      },
    );
  }
}
