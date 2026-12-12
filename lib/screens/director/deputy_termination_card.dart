import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_failure.dart';
import '../../data/models/deputy_termination.dart';
import '../../data/models/staff_account.dart';
import '../../data/models/termination.dart';
import '../../data/repositories/deputy_action_repository.dart';
import '../../data/services/access_cleanup.dart';
import '../../widgets/staff/terminate_dialog.dart';

/// The Deputy on the Directors' approvals screen. The Leading Director
/// proposes a termination, every Director approves, then the Leading
/// Director completes it. No replacement is named.
class DeputyTerminationCard extends StatefulWidget {
  final StaffAccount? deputy;
  final List<String> directors;
  final StaffAccount? me;
  final bool leading;

  const DeputyTerminationCard({
    super.key,
    required this.deputy,
    required this.directors,
    required this.me,
    required this.leading,
  });

  @override
  State<DeputyTerminationCard> createState() => _DeputyTerminationCardState();
}

class _DeputyTerminationCardState extends State<DeputyTerminationCard> {
  final _actions = DeputyActionRepository();
  late final _open = _actions.watchOpen();
  bool _busy = false;

  Future<void> _run(Future<String> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String message;
    try {
      message = await action();
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _confirm(String question) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _propose(StaffAccount deputy) async {
    final termination = await showDialog<Termination>(
      context: context,
      builder: (_) => TerminateDialog(
        name: deputy.name,
        consequence: 'They lose all access once every Director has approved.',
      ),
    );
    if (termination == null) return;
    await _run(() async {
      await _actions.propose(deputyUid: deputy.id, termination: termination);
      return 'Sent to the Directors for approval.';
    });
  }

  Future<void> _execute(DeputyTermination proposal) async {
    if (!await _confirm('Terminate the Deputy? This cannot be undone.')) {
      return;
    }
    await _run(() async {
      await _actions.execute(proposal);
      unawaited(AccessCleanup.cancel(proposal.deputyUid));
      return 'The Deputy has been terminated.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final deputy = widget.deputy;
    return StreamBuilder<DeputyTermination?>(
      stream: _open,
      builder: (context, open) {
        if (open.hasError) {
          return const Text('Could not load the Deputy. Try again.');
        }
        final proposal = open.data;
        final me = widget.me;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Divider(height: 32),
            if (deputy == null)
              const Text('There is no Deputy Principal.')
            else
              Text('Deputy: ${deputy.name}\n${deputy.email}'
                  '${deputy.isActive ? '' : '\nSuspended'}'),
            const SizedBox(height: 16),
            if (proposal != null) ...[
              const Text('Deputy termination waiting for approval'),
              Text('Reason: ${proposal.reason.label}'),
              if (proposal.note.isNotEmpty) Text('Note: ${proposal.note}'),
              Text('Approved: ${proposal.approvedBy(widget.directors)} of '
                  '${widget.directors.length} Directors'),
              const SizedBox(height: 16),
              if (me != null && !proposal.approvals.contains(me.id))
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (!await _confirm('Approve this termination?')) {
                            return;
                          }
                          await _run(() async {
                            await _actions.approve(proposal.id);
                            return 'Your approval is recorded.';
                          });
                        },
                  child: const Text('Approve'),
                ),
              if (widget.leading && proposal.isUnanimous(widget.directors))
                ElevatedButton(
                  onPressed: _busy ? null : () => _execute(proposal),
                  child: const Text('Terminate now'),
                ),
              if (widget.leading)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await _actions.cancel(proposal.id);
                            return 'Cancelled.';
                          }),
                  child: const Text('Cancel this termination'),
                ),
            ] else if (deputy != null && widget.leading)
              OutlinedButton(
                onPressed: _busy ? null : () => _propose(deputy),
                child: const Text('Terminate Deputy'),
              ),
          ],
        );
      },
    );
  }
}
