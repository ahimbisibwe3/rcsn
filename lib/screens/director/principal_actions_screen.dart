import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/errors/app_failure.dart';
import '../../data/models/principal_termination.dart';
import '../../data/models/staff_account.dart';
import '../../data/models/termination.dart';
import '../../data/repositories/principal_action_repository.dart';
import '../../data/repositories/staff_repository.dart';
import '../../data/services/access_cleanup.dart';
import '../../data/services/notification_api.dart';
import '../../core/constants/user_role.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_loading_indicator.dart';
import '../../widgets/device/issue_access_code.dart';
import '../../widgets/staff/director_drawer.dart';
import '../../widgets/staff/staff_drawer.dart';
import '../../widgets/staff/terminate_dialog.dart';
import 'deputy_termination_card.dart';
import 'replacement_dialog.dart';

/// Suspend, reinstate or terminate the Principal, and terminate the Deputy;
/// Directors approve here.
class PrincipalActionsScreen extends StatefulWidget {
  const PrincipalActionsScreen({super.key});

  @override
  State<PrincipalActionsScreen> createState() => _PrincipalActionsScreenState();
}

class _PrincipalActionsScreenState extends State<PrincipalActionsScreen> {
  final _staff = StaffRepository();
  final _actions = PrincipalActionRepository();
  late final _people = _staff.watchDirectorsAndPrincipal();
  late final _proposal = _actions.watchOpen();
  late final _roster = _actions.watchRoster();
  bool _busy = false;

  /// Tells the other Directors what just happened. Best effort: the action
  /// itself has already been saved, so a failure here changes nothing.
  Future<void> _tell(String event, String proposalId) async {
    final api = NotificationApi();
    try {
      await api.directorEvent(event: event, proposalId: proposalId);
    } catch (_) {
      // The other Directors still see the proposal on their approvals screen.
    } finally {
      api.close();
    }
  }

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

  Future<void> _toggle(StaffAccount principal) async {
    final suspend = principal.isActive;
    final verb = suspend ? 'Suspend' : 'Reinstate';
    if (!await _confirm('$verb ${principal.name}?')) return;
    await _run(() async {
      await _staff.setStatus(
        staffId: principal.id,
        status: suspend ? StaffStatus.suspended : StaffStatus.active,
      );
      if (suspend) unawaited(AccessCleanup.cancel(principal.id));
      return suspend ? 'Principal suspended.' : 'Principal reinstated.';
    });
  }

  Future<void> _propose(StaffAccount principal) async {
    final replacement = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const ReplacementDialog(),
    );
    if (replacement == null || !mounted) return;
    final termination = await showDialog<Termination>(
      context: context,
      builder: (_) => TerminateDialog(
        name: principal.name,
        consequence: '${replacement.$1} (${replacement.$2}) will replace them '
            'once every Director has approved.',
      ),
    );
    if (termination == null) return;
    await _run(() async {
      final id = await _actions.propose(
        principalUid: principal.id,
        replacementName: replacement.$1,
        replacementEmail: replacement.$2,
        termination: termination,
      );
      await _tell('termination_proposed', id);
      return 'Sent to the Directors for approval.';
    });
  }

  Future<void> _execute(PrincipalTermination proposal) async {
    if (!await _confirm(
        'Terminate the Principal and appoint ${proposal.replacementName}? '
        'This cannot be undone.')) {
      return;
    }
    await _run(() async {
      final emailed = await _actions.execute(proposal);
      unawaited(AccessCleanup.cancel(proposal.principalUid));
      await _tell('termination_executed', proposal.id);
      return emailed
          ? 'Done. Invite sent to ${proposal.replacementEmail}.'
          : 'Done, but the invite email failed. Use "Resend invite".';
    });
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().staffAccount;
    final leading = me?.isLeadingDirector ?? false;
    return Scaffold(
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: const Text('Principal and approvals'),
      ),
      drawer: directorDrawer(context, current: 'principal'),
      body: StreamBuilder<List<StaffAccount>>(
        stream: _people,
        builder: (context, people) => StreamBuilder<PrincipalTermination?>(
          stream: _proposal,
          builder: (context, open) => StreamBuilder<List<String>>(
            stream: _roster,
            builder: (context, roster) {
              if (people.hasError || open.hasError || roster.hasError) {
                return const Center(child: Text('Could not load. Try again.'));
              }
              if (!people.hasData ||
                  open.connectionState == ConnectionState.waiting ||
                  !roster.hasData) {
                return const AppLoadingIndicator();
              }
              final principal = people.data!
                  .where((s) =>
                      s.role == UserRole.principal &&
                      s.status != StaffStatus.terminated)
                  .firstOrNull;
              final deputy = people.data!
                  .where((s) =>
                      s.role == UserRole.deputyPrincipal &&
                      s.status != StaffStatus.terminated)
                  .firstOrNull;
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (principal == null)
                    const Text('There is no Principal yet.')
                  else
                    Text('${principal.name}\n${principal.email}'
                        '${principal.isActive ? '' : '\nSuspended'}'),
                  const SizedBox(height: 16),
                  if (principal != null && leading)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _toggle(principal),
                      child: Text(principal.isActive ? 'Suspend' : 'Reinstate'),
                    ),
                  if (principal != null && leading && principal.isActive)
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => issueAccessCodeFor(
                                context,
                                uid: principal.id,
                                name: principal.name,
                              ),
                      child: const Text('New access code'),
                    ),
                  if (open.data != null)
                    ..._proposalWidgets(open.data!, roster.data!, me, leading)
                  else if (principal != null && leading)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _propose(principal),
                      child: const Text('Terminate and replace'),
                    ),
                  DeputyTerminationCard(
                    deputy: deputy,
                    directors: roster.data!,
                    me: me,
                    leading: leading,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _proposalWidgets(
    PrincipalTermination p,
    List<String> directors,
    StaffAccount? me,
    bool leading,
  ) =>
      [
        const Divider(height: 32),
        const Text('Termination waiting for approval'),
        Text('Reason: ${p.reason.label}'),
        if (p.note.isNotEmpty) Text('Note: ${p.note}'),
        Text('Replacement: ${p.replacementName} (${p.replacementEmail})'),
        Text('Approved: ${p.approvedBy(directors)} of ${directors.length} '
            'Directors'),
        const SizedBox(height: 16),
        if (me != null && !p.approvals.contains(me.id))
          ElevatedButton(
            onPressed: _busy
                ? null
                : () async {
                    if (!await _confirm('Approve this termination?')) return;
                    await _run(() async {
                      await _actions.approve(p.id);
                      await _tell('termination_approved', p.id);
                      return 'Your approval is recorded.';
                    });
                  },
            child: const Text('Approve'),
          ),
        if (leading && p.isUnanimous(directors))
          ElevatedButton(
            onPressed: _busy ? null : () => _execute(p),
            child: const Text('Terminate now'),
          ),
        if (leading)
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                      await _actions.cancel(p.id);
                      await _tell('termination_cancelled', p.id);
                      return 'Cancelled.';
                    }),
            child: const Text('Cancel this termination'),
          ),
      ];
}
