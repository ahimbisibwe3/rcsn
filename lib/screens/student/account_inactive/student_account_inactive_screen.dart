import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../data/models/student_status.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/app_error_display.dart';

/// Inactive student; can still sign out.
class StudentAccountInactiveScreen extends StatelessWidget {
  const StudentAccountInactiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>().currentStudent;

    if (student == null) {
      return Scaffold(
        body: const AppErrorDisplay(
          failure: UnknownFailure('No student session found.'),
        ),
      );
    }

    // A record that a re-entry replaced still finds the student, and says
    // which number to use now.
    final moved = student.movedTo;
    final (title, message) = switch (student.status) {
      StudentStatus.archived when moved != null => (
          'New Student Number',
          'You now have a new student number: $moved. Ask the Registrar to '
              'link it to your account.',
        ),
      StudentStatus.courseTerminated => (
          'Course Terminated',
          'Your course enrolment has been terminated. Contact the Registrar '
              'if you believe this is a mistake.',
        ),
      StudentStatus.graduated => (
          'Graduated',
          'You have completed your course. Contact the Registrar if you '
              'need your records.',
        ),
      StudentStatus.onLeave => (
          'On Leave',
          'You are on leave from your course. Contact the Registrar about '
              'returning.',
        ),
      StudentStatus.completedCourse => (
          'Course Completed',
          'You have completed your course. Contact the Registrar if you '
              'need your records.',
        ),
      StudentStatus.transferredOut => (
          'Transferred Out',
          'You have transferred out of the school. Contact the Registrar '
              'if you need your records.',
        ),
      StudentStatus.archived => (
          'Account Archived',
          'Your record has been archived. Contact the Registrar for '
              'more information.',
        ),
      _ => (
          'Account Suspended',
          'Your account has been suspended. Contact the Registrar for '
              'more information.',
        ),
    };

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.block,
                size: 56,
                color: Colors.grey.shade600,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                icon: const Icon(Icons.exit_to_app, size: 18),
                label: const Text('Sign out'),
                onPressed: () async {
                  await context.read<StudentProvider>().clearSession();
                  if (context.mounted) {
                    context.go(AppRoutes.studentStart);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
