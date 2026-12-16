import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/models/tutor_account.dart';
import '../../../providers/tutor_provider.dart';
import '../../../widgets/device/issue_access_code.dart';
import 'assign_subject_dialog.dart';
import 'tutor_assignment_list.dart';
import '../../../core/constants/user_role.dart';
import '../../../widgets/profile/profile_avatar.dart';

part 'tutor_tile_status_color.dart';
part 'tutor_tile_show_assign_dialog.dart';

class TutorTile extends StatelessWidget {
  final TutorAccount tutor;
  final TutorProvider tutorProvider;

  const TutorTile({super.key, required this.tutor, required this.tutorProvider});

  @override
  Widget build(BuildContext context) {
    final access = StaffAccess.of(context);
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
}
