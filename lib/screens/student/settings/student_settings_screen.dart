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
import 'change_pin_dialog.dart';
import 'settings_info_row.dart';
import 'student_photo_card.dart';

/// The student's details, PIN change, and sign out (confirmed first), for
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

    final trackLabel = kTrackDefinitions[student.programType]?.label ??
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

          // Student identity
          SettingsSectionLabel(text: 'Account'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(student.name, style: AppTypography.heading3(context)),
                  const SizedBox(height: 4),
                  Text(trackLabel, style: AppTypography.bodyMuted(context)),
                  Text(
                    'Year ${student.year} · Semester ${student.semester}',
                    style: AppTypography.caption(context),
                  ),
                  const Divider(height: 24),
                  SettingsInfoRow(label: 'Student number', value: student.studentNumber),
                  SettingsInfoRow(
                    label: 'Status',
                    value: student.status.label,
                    valueColor: student.isActive ? AppColors.success : AppColors.error,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 32),

          // PIN: changing it needs a sign-in just now.
          SettingsSectionLabel(text: 'Security'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'PIN',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'You enter your PIN each time you sign in. To change it '
                    'you sign in again first.',
                    style: AppTypography.caption(context),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.pin, size: 18),
                    label: const Text('Change PIN'),
                    onPressed: () => _changePin(context),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Sign out — the borrowed-phone solution
          SettingsSectionLabel(text: 'Session'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sign out',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Signs you out and removes your downloaded files from '
                    'this device. Use this if you are borrowing someone '
                    'else\'s phone, or before handing your phone to another '
                    'student. Next time you sign in, you enter your PIN.',
                    style: AppTypography.caption(context),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                    ),
                    icon: const Icon(Icons.exit_to_app, size: 18),
                    label: const Text('Sign out'),
                    onPressed: () => _confirmSignOut(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _changePin(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => const ChangePinDialog(),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Your PIN was changed.')));
    }
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will need to sign in and enter your PIN again to see your '
          'academic information.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    await context.read<StudentProvider>().clearSession();
    // The router redirects.
  }
}
