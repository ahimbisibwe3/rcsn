part of 'student_dashboard_screen.dart';

extension _StudentDashboardTopChildren on _StudentDashboardScreenState {
  List<Widget> _appBarActions(BuildContext context, StudentRecord student) {
    return [
      StudentNoticeBell(
        key: ValueKey('notices ${student.studentNumber}'),
        student: student,
      ),
      IconButton(
        icon: const Icon(Icons.calendar_month),
        tooltip: 'Timetables',
        onPressed: () => context.push(AppRoutes.studentTimetables),
      ),
      IconButton(
        icon: const Icon(Icons.settings_outlined),
        tooltip: 'Settings',
        onPressed: () =>
            context.push(AppRoutes.studentSettings),
      ),
    ];
  }

  List<Widget> _linkChildren(BuildContext context, StudentRecord student) {
    return [
      StudentInfoCard(student: student),

      ListTile(
        leading: const Icon(Icons.grading, color: AppColors.primary),
        title: const Text('My coursework results'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(AppRoutes.studentResults),
      ),

      ListTile(
        leading: const Icon(Icons.workspace_premium,
            color: AppColors.primary),
        title: const Text('My UHPAB results'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(AppRoutes.studentUhpab),
      ),

      ListTile(
        leading: const Icon(Icons.payments, color: AppColors.primary),
        title: const Text('My fees'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push(AppRoutes.studentFees),
      ),

      AttendanceTile(
        key: ValueKey('attendance ${student.studentNumber}'),
        studentNumber: student.studentNumber,
      ),

      PlacementTile(
        key: ValueKey('placements ${student.studentNumber}'),
        studentNumber: student.studentNumber,
      ),

      DisciplineTile(key: ValueKey(student.studentNumber), studentNumber: student.studentNumber),

      const Divider(height: 1),
    ];
  }
}
