import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/staff_access.dart';
import '../../data/models/pending_action.dart';
import '../../data/repositories/verification_repository.dart';

/// Waiting requests (senior) or own (assistant).
class ApprovalsHomeCard extends StatefulWidget {
  final StaffAccess access;
  final VoidCallback onTap;

  const ApprovalsHomeCard({
    super.key,
    required this.access,
    required this.onTap,
  });

  @override
  State<ApprovalsHomeCard> createState() => _ApprovalsHomeCardState();
}

class _ApprovalsHomeCardState extends State<ApprovalsHomeCard> {
  late final Stream<List<PendingAction>>? _waiting =
      widget.access.senior == null
          ? null
          : VerificationRepository().watchPending(widget.access.senior!);

  @override
  Widget build(BuildContext context) {
    if (!widget.access.takesPartInApprovals) return const SizedBox.shrink();
    return StreamBuilder<List<PendingAction>>(
      stream: _waiting,
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return Card(
          child: ListTile(
            leading: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.task_alt, color: AppColors.primary),
            ),
            title: Text(
              widget.access.senior == null
                  ? 'My requests'
                  : count == 0
                      ? 'Approvals'
                      : '$count waiting for your approval',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onTap,
          ),
        );
      },
    );
  }
}
