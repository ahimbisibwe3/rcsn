import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/student_number.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import 'settings_section_label.dart';
import 'username_dialog.dart';
import 'settings_info_row.dart';
import 'student_photo_card.dart';
import '../../../data/models/student_record.dart';

part 'student_settings_screen_change_pin.dart';
part 'student_settings_screen_account.dart';
part 'student_settings_screen_sections.dart';

/// The student's details, username, and sign out (confirmed first), for
/// borrowed phones.
class StudentSettingsScreen extends StatelessWidget {
  const StudentSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>().currentStudent;

    if (student == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: const AppErrorDisplay(
          failure: UnknownFailure('No active student session.'),
        ),
      );
    }

    final trackLabel =
        kTrackDefinitions[student.programType]?.label ??
        student.programType.name;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          StudentPhotoCard(
            studentKey: StudentNumber.bioKey(student.studentNumber),
            name: student.name,
          ),
          const SizedBox(height: 16),

          ..._accountSection(context, student, trackLabel),

          const SizedBox(height: 32),

          ..._securitySection(context),

          const SizedBox(height: 32),

          ..._sessionSection(context),
        ],
      ),
    );
  }
}
