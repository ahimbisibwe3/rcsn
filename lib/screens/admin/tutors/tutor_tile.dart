import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/models/tutor_account.dart';
import '../../../providers/tutor_provider.dart';
import '../../../widgets/device/issue_access_code.dart';
import 'assign_subject_dialog.dart';
import 'tutor_assignment_list.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/user_role.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/profile/profile_avatar.dart';
import '../../../widgets/profile/remove_photo.dart';

class TutorTile extends StatelessWidget {
  final TutorAccount tutor;
  final TutorProvider tutorProvider;

  const TutorTile({super.key, required this.tutor, required this.tutorProvider});

  Color _statusColor() {
    switch (tutor.status) {
      case AccountStatus.pending:
        return Colors.blueGrey;
      case AccountStatus.active:
        return Colors.green;
      case AccountStatus.suspended:
        return Colors.orange;
      case AccountStatus.terminated:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = StaffAccess.of(context);
    final principalLevel =
        context.read<AuthProvider>().resolvedRole?.isPrincipalLevel ?? false;
    return ExpansionTile(
      leading: ProfileAvatar(uid: tutor.id, name: tutor.name),
      title: Text(tutor.name),
      subtitle: Text(tutor.email),
      trailing: Chip(
        label: Text(
          tutor.status.name,
          style: const TextStyle(fontSize: 11, color: Colors.white),
        ),
        backgroundColor: _statusColor(),
        padding: EdgeInsets.zero,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A new registration waits for approval; nothing else applies.
              if (tutor.isPending && tutor.phone.isNotEmpty) ...[
                Text('Phone: ${tutor.phone}'),
                const SizedBox(height: 8),
              ],
              if (tutor.isPending)
                if (access.canApproveTutors)
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _approve(context),
                          child: const Text('Approve'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: const BorderSide(color: Colors.red),
                          ),
                          onPressed: () => _reject(context),
                          child: const Text('Reject'),
                        ),
                      ),
                    ],
                  )
                else
                  const Text('Waiting for the Principal or Deputy Principal to approve.')
              // Assigning tutors to subjects is academic: the Registrar's.
              else if (access.canAssignTutors)
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_link),
                  label: const Text('Assign to Subject'),
                  onPressed: () => _showAssignDialog(context),
                ),
              if (!tutor.isPending && access.canAssignTutors)
                TutorAssignmentList(
                  tutorId: tutor.id,
                  tutorProvider: tutorProvider,
                ),
              if (!tutor.isPending &&
                  access.canAssignTutors &&
                  access.canSuspendTutors)
                const SizedBox(height: 8),
              if (!tutor.isPending && access.canSuspendTutors)
                Row(
                  children: [
                    Expanded(child: _buildStatusToggleButton(context)),
                  ],
                ),
              if (principalLevel)
                TextButton.icon(
                  icon: const Icon(Icons.no_photography),
                  label: const Text('Remove photo'),
                  onPressed: () => removeProfilePhoto(context,
                      uid: tutor.id, name: tutor.name),
                ),
              // Lost phone or code: the Principal or Deputy hands over a new one.
              if (tutor.status == AccountStatus.active &&
                  access.canIssueTutorCodes) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.password),
                  label: const Text('New access code'),
                  onPressed: () => issueAccessCodeFor(
                    context,
                    uid: tutor.id,
                    name: tutor.name,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Button depends on status (Suspend or Reactivate).
  Widget _buildStatusToggleButton(BuildContext context) {
    if (tutor.status == AccountStatus.suspended) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.green,
          side: const BorderSide(color: Colors.green),
        ),
        onPressed: () => _setStatus(context, AccountStatus.active),
        child: const Text('Reactivate'),
      );
    }

    return OutlinedButton(
      onPressed: () => _setStatus(context, AccountStatus.suspended),
      child: const Text('Suspend'),
    );
  }

  /// Shows why nothing changed, including "sent for approval".
  Future<void> _setStatus(BuildContext context, AccountStatus status) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await tutorProvider.updateTutorStatus(tutorId: tutor.id, status: status);
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _approve(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await tutorProvider.approveTutor(tutor.id);
      messenger.showSnackBar(
        SnackBar(content: Text('${tutor.name} approved.')),
      );
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reject(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Reject ${tutor.name}?'),
        content: const Text(
          'The registration is removed and they are signed out. Their login '
          'still exists, so to try again they must register with a different '
          'email.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await tutorProvider.rejectTutor(tutor.id);
      messenger.showSnackBar(
        SnackBar(content: Text('${tutor.name} rejected.')),
      );
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showAssignDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AssignSubjectDialog(
        tutorId: tutor.id,
        tutorProvider: tutorProvider,
      ),
    );
  }
}
