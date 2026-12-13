import '../../data/services/approval_announcer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/errors/app_failure.dart';
import '../../data/models/notice.dart';
import '../../data/models/pending_action.dart';
import '../../data/models/public_post.dart';
import '../../data/repositories/public_post_repository.dart';
import '../../data/repositories/notice_repository.dart';
import '../../data/repositories/verification_repository.dart';
import '../../data/services/pending_action_executor.dart';
import '../../providers/auth_provider.dart';
import '../public/public_post_widgets.dart';
import 'reject_dialog.dart';

/// One proposal, with everything it would write.
class PendingActionCard extends StatefulWidget {
  final PendingAction action;

  /// True for the senior, who approves or rejects.
  final bool canDecide;

  const PendingActionCard({
    super.key,
    required this.action,
    required this.canDecide,
  });

  @override
  State<PendingActionCard> createState() => _PendingActionCardState();
}

class _PendingActionCardState extends State<PendingActionCard> {
  bool _busy = false;

  PendingAction get action => widget.action;

  Future<void> _reject() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RejectDialog(),
    );
    if (reason != null && mounted) {
      await _decide(PendingStatus.rejected, reason);
    }
  }

  Future<void> _decide(PendingStatus status, String reason) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = context.read<AuthProvider>().staffAccount?.name ?? '';
    // Approving removes this card from the list while it is still working.
    final sent = action;
    setState(() => _busy = true);
    try {
      // Applied first: if that fails the request stays waiting.
      if (status == PendingStatus.approved) {
        await PendingActionExecutor().apply(sent);
      }
      await VerificationRepository().decide(sent.id, status, reason);
      // A rejected Deputy post would otherwise sit pending for ever.
      if (status == PendingStatus.rejected &&
          sent.type == PendingType.postPublish) {
        try {
          await PublicPostRepository()
              .moderate('${sent.payload['postId']}', PostStatus.archived);
        } on AppFailure {
          // The rejection stands; the post can still be archived from the
          // review screen.
        }
      }
      // The Worker saves the notice and pushes it. If it cannot be reached,
      // the in-app notice is still saved from here.
      final announced = await announceApproval('decided', sent.id);
      try {
        final body = status == PendingStatus.approved
            ? sent.summary
            : '${sent.summary}\nReason: $reason';
        if (!announced) await NoticeRepository().send(
          toUid: sent.requestedBy,
          kind: NoticeKind.verificationResult,
          title: 'Request ${status.label.toLowerCase()}',
          body: body.length > 1000 ? body.substring(0, 1000) : body,
          fromName: name,
          ref: (type: 'pending_action', id: sent.id),
        );
      } on AppFailure {
        // The decision stands; the assistant still sees it in My requests.
      }
      messenger.showSnackBar(SnackBar(content: Text('${status.label}.')));
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final when = action.createdAt == null
        ? ''
        : ' · ${formatPostDate(action.createdAt)}';
    return Card(
      child: ExpansionTile(
        title: Text(action.summary),
        subtitle: Text(
          '${action.type?.label ?? 'Unknown request'} · '
          '${widget.canDecide ? action.requestedByName : action.status.label}'
          '$when'
          '${action.reason.isEmpty ? '' : '\nReason: ${action.reason}'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(describePayload(action.payload).join('\n')),
          if (widget.canDecide)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : _reject,
                  child: const Text('Reject'),
                ),
                FilledButton(
                  onPressed: _busy || !action.canApprove
                      ? null
                      : () => _decide(PendingStatus.approved, ''),
                  child: Text(_busy ? 'Saving...' : 'Approve'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
