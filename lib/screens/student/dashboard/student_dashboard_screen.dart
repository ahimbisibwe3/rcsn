import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/models/subject.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/attendance/attendance_tile.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/discipline/discipline_tile.dart';
import '../../../widgets/placement/placement_tile.dart';
import 'student_info_card.dart';
import 'student_notice_bell.dart';
import 'student_subject_tile.dart';

/// Student home: details and their class's subjects (live).
class StudentDashboardScreen extends StatefulWidget {
  const StudentDashboardScreen({super.key});

  @override
  State<StudentDashboardScreen> createState() =>
      _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>().currentStudent;

    if (student == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student Dashboard')),
        body: const AppErrorDisplay(
          failure: UnknownFailure(
            'No active student session. Please enter your student number to '
            'continue.',
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Hi, ${student.name.split(' ').first}'),
        actions: [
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
        ],
      ),
      // Scroll the whole page for small phones.
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Your Subjects',
                style: AppTypography.heading3(context),
              ),
            ),

            StreamBuilder<List<Subject>>(
              stream: StructureRepository()
                  .watchSubjectsForTrack(student.programType),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const AppLoadingIndicator();
                }

                if (snapshot.hasError) {
                  return AppErrorDisplay(
                    failure: UnknownFailure(snapshot.error.toString()),
                  );
                }

                final allSubjects = snapshot.data ?? [];
                final subjects = allSubjects
                    .where(
                      (s) =>
                          s.year == student.year &&
                          s.semester == student.semester,
                    )
                    .toList();

                if (subjects.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.book_outlined,
                    title: 'No subjects yet',
                    message:
                        'No subjects are set up for your year and semester yet. '
                        'Check back later.',
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: subjects.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, indent: 72),
                  itemBuilder: (context, index) {
                    final subject = subjects[index];
                    return SubjectTile(
                      subject: subject,
                      onTap: () => context.push(
                        AppRoutes.studentSubject,
                        extra: subject,
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// --- Sub-widgets ---
