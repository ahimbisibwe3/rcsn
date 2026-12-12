import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/services/student_account_api.dart';

/// The Registrar's and Principal level's corrections to a student's sign-in
/// account: unlink it, or move it to another student number.
class StudentAccountSection extends StatelessWidget {
  final String studentNumber;
  const StudentAccountSection({super.key, required this.studentNumber});

  Future<void> _run(
    BuildContext context,
    String done,
    Future<void> Function(StudentAccountApi api) action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final api = StudentAccountApi();
    var message = done;
    try {
      await action(api);
    } on AppFailure catch (e) {
      message = e.message;
    } finally {
      api.close();
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _unlink(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlink this account?'),
        content: const Text(
          'The student signs in again and claims the number. Their PIN is '
          'removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await _run(context, 'Account unlinked.', (api) => api.unlink(studentNumber));
  }

  Future<void> _move(BuildContext context) async {
    final controller = TextEditingController();
    final number = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move account to another number'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'New student number'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Move'),
          ),
        ],
      ),
    );
    if (number == null || number.trim().isEmpty || !context.mounted) return;
    await _run(
      context,
      'Account moved.',
      (api) => api.relink(studentNumber, number.trim()),
    );
  }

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
