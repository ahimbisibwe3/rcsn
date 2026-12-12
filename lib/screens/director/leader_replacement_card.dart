import 'package:material_ui/material_ui.dart';

import '../../core/constants/user_role.dart';
import '../../core/errors/app_failure.dart';
import '../../data/models/leader_replacement.dart';
import '../../data/models/staff_account.dart';
import '../../data/repositories/leadership_repository.dart';
import '../../data/repositories/principal_action_repository.dart';
import 'confirm_dialog.dart';
import 'propose_leader_dialog.dart';
import 'tell_directors.dart';

/// Replacing a lost Leading Director: propose, approve, complete, cancel.
class LeaderReplacementCard extends StatefulWidget {
  final StaffAccount me;

  /// Directors and the Principal, without terminated records.
  final List<StaffAccount> people;

  const LeaderReplacementCard({
    super.key,
    required this.me,
    required this.people,
  });

  @override
  State<LeaderReplacementCard> createState() => _LeaderReplacementCardState();
}

class _LeaderReplacementCardState extends State<LeaderReplacementCard> {
  final _repository = LeadershipRepository();
  late final _open = _repository.watchOpenReplacements();
  late final _roster = PrincipalActionRepository().watchRoster();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    var message = done;
    try {
      await action();
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _confirmThen(
    String question,
    Future<void> Function() action,
    String done,
  ) async {
    if (!await confirmAction(context, question) || !mounted) return;
    await _run(action, done);
  }

  Future<void> _propose(String leaderUid, List<StaffAccount> candidates) async {
    final choice = await showDialog<(String, String)>(
      context: context,
      builder: (_) => ProposeLeaderDialog(candidates: candidates),
    );
    if (choice == null || !mounted) return;
    await _run(
      () async {
        final id = await _repository.proposeReplacement(
          leaderUid: leaderUid,
          candidateUid: choice.$1,
          note: choice.$2,
        );
        await tellDirectors('replacement_proposed', id);
      },
      'Sent to the other Directors for approval.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final directors = [
      for (final s in widget.people)
        if (s.role == UserRole.director) s,
    ];
    final leader = directors.where((s) => s.isLeadingDirector).firstOrNull;
    if (leader == null) return const SizedBox.shrink();
    final candidates = [
      for (final s in directors)
        if (s.isActive && s.id != leader.id) s,
    ];
    return StreamBuilder<List<LeaderReplacement>>(
      stream: _open,
      builder: (context, open) => StreamBuilder<List<String>>(
        stream: _roster,
        builder: (context, roster) {
          if (open.hasError || roster.hasError) {
            return const ListTile(
              title: Text('Could not load leadership approvals.'),
            );
          }
          if (!open.hasData || !roster.hasData) return const SizedBox.shrink();
          // A proposal about an earlier leader, or a removed Director, can no
          // longer be completed, so it is not shown.
          final current = [
            for (final p in open.data!)
              if (p.leaderUid == leader.id &&
                  candidates.any((s) => s.id == p.candidateUid))
                p,
          ];
          if (current.isEmpty) {
            if (widget.me.id == leader.id) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton(
                onPressed:
                    _busy ? null : () => _propose(leader.id, candidates),
                child: const Text('Leading Director\'s account is lost'),
              ),
            );
          }
          return Column(
            children: [
              for (final p in current)
                _proposal(
                  p,
                  roster.data!,
                  candidates.firstWhere((s) => s.id == p.candidateUid).name,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _proposal(LeaderReplacement p, List<String> roster, String name) {
    final me = widget.me.id;
    final isOldLeader = me == p.leaderUid;
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Proposal: $name becomes the Leading Director'),
            if (p.note.isNotEmpty) Text('Note: ${p.note}'),
            Text('Approved: ${p.approvedBy(roster)} of '
                '${p.approversIn(roster).length} Directors'),
            Wrap(
              spacing: 8,
              children: [
                if (!isOldLeader && !p.approvals.contains(me))
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _confirmThen(
                              'Approve $name as the Leading Director?',
                              () async {
                                await _repository.approve(p.id);
                                await tellDirectors('replacement_approved', p.id);
                              },
                              'Your approval is recorded.',
                            ),
                    child: const Text('Approve'),
                  ),
                if (!isOldLeader && p.isApproved(roster))
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _confirmThen(
                              'Make $name the Leading Director now?',
                              () async {
                                await _repository.execute(p);
                                await tellDirectors('replacement_executed', p.id);
                              },
                              '$name is now the Leading Director.',
                            ),
                    child: const Text('Complete'),
                  ),
                if (isOldLeader || me == p.createdBy)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                              () async {
                                await _repository.cancel(p.id);
                                await tellDirectors('replacement_cancelled', p.id);
                              },
                              'Cancelled.',
                            ),
                    child: const Text('Cancel proposal'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
