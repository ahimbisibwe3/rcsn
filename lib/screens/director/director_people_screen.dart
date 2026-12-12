import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/user_role.dart';
import '../../core/errors/app_failure.dart';
import '../../data/models/staff_account.dart';
import '../../data/models/termination.dart';
import '../../data/repositories/leadership_repository.dart';
import '../../data/repositories/staff_repository.dart';
import '../../data/services/access_cleanup.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_error_display.dart';
import '../../widgets/common/app_loading_indicator.dart';
import '../../widgets/device/issue_access_code.dart';
import '../../widgets/staff/director_drawer.dart';
import '../../widgets/staff/staff_drawer.dart';
import '../../widgets/staff/terminate_dialog.dart';
import 'confirm_dialog.dart';
import 'invite_dialog.dart';
import 'leader_replacement_card.dart';
import 'tell_directors.dart';

/// The Directors, or (with [principal]) the Principal. The Leading Director
/// invites, removes and reinstates Directors and hands over; the others can
/// replace a lost leader.
class DirectorPeopleScreen extends StatefulWidget {
  final bool principal;

  const DirectorPeopleScreen({super.key, required this.principal});

  @override
  State<DirectorPeopleScreen> createState() => _DirectorPeopleScreenState();
}

class _DirectorPeopleScreenState extends State<DirectorPeopleScreen> {
  final _repository = StaffRepository();
  final _leadership = LeadershipRepository();
  late final Stream<List<StaffAccount>> _people =
      _repository.watchDirectorsAndPrincipal();

  Future<void> _invite(bool hasPrincipal, bool hasDeputy) async {
    final messenger = ScaffoldMessenger.of(context);
    final email = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => InviteDialog(
        repository: _repository,
        hasPrincipal: hasPrincipal,
        hasDeputy: hasDeputy,
      ),
    );
    if (email != null) {
      messenger.showSnackBar(SnackBar(content: Text('Invite sent to $email.')));
    }
  }

  Future<void> _resend(String email) async {
    final messenger = ScaffoldMessenger.of(context);
    var message = 'Invite sent to $email.';
    try {
      await _repository.resendInvite(email);
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _change(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    var message = done;
    try {
      await action();
    } on AppFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handOver(StaffAccount to) async {
    final yes = await confirmAction(
      context,
      'Make ${to.name} the Leading Director? You will no longer lead.',
    );
    if (!yes || !mounted) return;
    await _change(
      () async {
        await _leadership.handOver(to.id);
        await tellDirectors('leader_handed_over', to.id);
      },
      '${to.name} is now the Leading Director.',
    );
  }

  Future<void> _remove(StaffAccount director) async {
    final termination = await showDialog<Termination>(
      context: context,
      builder: (_) => TerminateDialog(
        name: director.name,
        consequence: 'They will lose all Director access.',
      ),
    );
    if (termination == null || !mounted) return;
    await _change(
      () async {
        await _leadership.removeDirector(director.id, termination);
        unawaited(AccessCleanup.cancel(director.id));
        await tellDirectors('director_removed', director.id);
      },
      '${director.name} was removed.',
    );
  }

  Future<void> _reinstate(StaffAccount director) async {
    final yes = await confirmAction(
      context,
      'Reinstate ${director.name} as a Director?',
    );
    if (!yes || !mounted) return;
    await _change(
      () async {
        await _leadership.reinstateDirector(director.id);
        await tellDirectors('director_reinstated', director.id);
      },
      '${director.name} is a Director again.',
    );
  }

  Widget _menu(StaffAccount s) => PopupMenuButton<String>(
        onSelected: (choice) => switch (choice) {
          'resend' => _resend(s.email),
          'handOver' => _handOver(s),
          'code' => issueAccessCodeFor(context, uid: s.id, name: s.name),
          _ => _remove(s),
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'resend', child: Text('Resend invite')),
          if (s.role == UserRole.director && s.isActive) ...const [
            PopupMenuItem(value: 'handOver', child: Text('Hand over leading')),
            PopupMenuItem(value: 'remove', child: Text('Remove Director')),
          ],
          // The Leading Director issues codes for the other Directors.
          if (s.role == UserRole.director &&
              s.isActive &&
              !s.isLeadingDirector &&
              (context.read<AuthProvider>().staffAccount?.isLeadingDirector ??
                  false))
            const PopupMenuItem(value: 'code', child: Text('New access code')),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().staffAccount;
    final canInvite = me?.isLeadingDirector ?? false;
    return StreamBuilder<List<StaffAccount>>(
      stream: _people,
      builder: (context, snapshot) {
        final people = [
          for (final s in snapshot.data ?? const <StaffAccount>[])
            if (s.status != StaffStatus.terminated) s,
        ]..sort((a, b) {
            int rank(StaffAccount s) => s.isLeadingDirector
                ? 0
                : s.role == UserRole.director
                    ? 1
                    : 2;
            final byRank = rank(a).compareTo(rank(b));
            return byRank != 0 ? byRank : a.name.compareTo(b.name);
          });
        final removed = [
          for (final s in snapshot.data ?? const <StaffAccount>[])
            if (s.role == UserRole.director &&
                s.status == StaffStatus.terminated)
              s,
        ];
        final hasPrincipal = people.any((s) => s.role == UserRole.principal);
        final hasDeputy =
            people.any((s) => s.role == UserRole.deputyPrincipal);
        // The Principal page lists the Principal and the Deputy.
        final shown = [
          for (final s in people)
            if ((s.role != UserRole.director) == widget.principal) s,
        ];
        return Scaffold(
          appBar: AppBar(
            leading: const DrawerMenuButton(),
            title: Text(widget.principal ? 'Principal and Deputy' : 'Directors'),
          ),
          drawer: directorDrawer(
            context,
            current: widget.principal ? 'principal-info' : 'directors',
          ),
          floatingActionButton: canInvite && snapshot.hasData
              ? FloatingActionButton.extended(
                  onPressed: () => _invite(hasPrincipal, hasDeputy),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Invite'),
                )
              : null,
          body: snapshot.hasError
              ? const AppErrorDisplay(
                  failure: UnknownFailure('Could not load the list.'),
                )
              : !snapshot.hasData
                  ? const AppLoadingIndicator()
                  : ListView(
                      children: [
                        if (shown.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              widget.principal
                                  ? 'There is no Principal yet.'
                                  : 'There are no Directors yet.',
                            ),
                          ),
                        for (final s in shown)
                          ListTile(
                            title: Text(s.name),
                            subtitle: Text('${s.positionLabel}\n${s.email}'),
                            isThreeLine: true,
                            trailing: canInvite && s.id != me?.id
                                ? _menu(s)
                                : null,
                          ),
                        if (!widget.principal && canInvite && removed.isNotEmpty) ...[
                          const ListTile(title: Text('Removed Directors')),
                          for (final s in removed)
                            ListTile(
                              title: Text(s.name),
                              subtitle: Text(s.email),
                              trailing: TextButton(
                                onPressed: () => _reinstate(s),
                                child: const Text('Reinstate'),
                              ),
                            ),
                        ],
                        if (me != null && me.role == UserRole.director)
                          LeaderReplacementCard(me: me, people: people),
                        // Room for the Invite button.
                        const SizedBox(height: 88),
                      ],
                    ),
        );
      },
    );
  }
}
