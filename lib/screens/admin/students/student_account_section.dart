import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/services/student_account_api.dart';

part 'student_account_section_run.dart';

/// The Registrar's and Principal level's corrections to a student's sign-in
/// account: unlink it, or move it to another student number.
class StudentAccountSection extends StatelessWidget {
  final String studentNumber;
  const StudentAccountSection({super.key, required this.studentNumber});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () => _unlink(context),
            icon: const Icon(Icons.link_off),
            label: const Text('Unlink account'),
          ),
          OutlinedButton.icon(
            onPressed: () => _move(context),
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Move to another number'),
          ),
        ],
      );
}
