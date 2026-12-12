import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/user_role.dart';
import '../../core/errors/app_failure.dart';
import '../../data/models/staff_account.dart';
import '../../data/models/termination.dart';
import '../../data/models/tutor_account.dart';
import '../../data/repositories/account_exit_repository.dart';
import '../../data/repositories/staff_repository.dart';
import '../../data/repositories/tutor_repository.dart';
import '../../data/services/access_cleanup.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_loading_indicator.dart';
import '../../widgets/staff/director_drawer.dart';
import '../../widgets/staff/staff_drawer.dart';
import '../../widgets/staff/terminate_dialog.dart';
import 'confirm_dialog.dart';
import '../../widgets/profile/profile_avatar.dart';

/// Every staff member and tutor, for the Directors. Any Director suspends or
/// reactivates; only the Leading Director terminates or reinstates. The
/// Principal and the Deputy are handled on "Principal and approvals" and
/// "Principal and Deputy", and the Directors on "Directors".
class DirectorStaffScreen extends StatefulWidget {
  const DirectorStaffScreen({super.key});

  @override
  State<DirectorStaffScreen> createState() => _DirectorStaffScreenState();
}

class _DirectorStaffScreenState extends State<DirectorStaffScreen> {
  final _staffRepository = StaffRepository();
  final _tutorRepository = TutorRepository();
  final _exits = AccountExitRepository();
  late final _staff = _staffRepository.watchAllStaff();
  late final _tutors = _tutorRepository.watchAllTutors();
  String? _busyId;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(String id, Future<String> Function() action) async {
    setState(() => _busyId = id);
    try {
      _snack(await action());
    } on AppFailure catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _toggleStaff(StaffAccount s) async {
    final suspending = s.isActive;
    if (!await confirmAction(
      context,
      suspending ? 'Suspend ${s.name}?' : 'Reactivate ${s.name}?',
    )) {
      return;
    }
    await _run(s.id, () async {
      await _staffRepository.setStatus(
        staffId: s.id,
        status: suspending ? StaffStatus.suspended : StaffStatus.active,
      );
      if (suspending) unawaited(AccessCleanup.cancel(s.id));
      return suspending ? '${s.name} suspended.' : '${s.name} reactivated.';
    });
  }

  Future<void> _terminateStaff(StaffAccount s) async {
    final ending = await showDialog<Termination>(
      context: context,
      builder: (_) => TerminateDialog(
        name: s.name,
        consequence:
            'They lose all access straight away and move to the '
            'Archive.',
      ),
    );
    if (ending == null || !mounted) return;
    await _run(s.id, () async {
      await _exits.terminateStaff(s.id, ending.reason, ending.note);
      unawaited(AccessCleanup.cancel(s.id));
      return '${s.name} terminated.';
    });
  }

  Future<void> _reinstateStaff(StaffAccount s) async {
    if (!await confirmAction(context, 'Reinstate ${s.name}?')) return;
    await _run(s.id, () async {
      await _exits.reinstateStaff(s.id);
      return '${s.name} reinstated.';
    });
  }

  Future<void> _toggleTutor(TutorAccount t) async {
    final suspending = t.isActive;
    if (!await confirmAction(
      context,
      suspending ? 'Suspend ${t.name}?' : 'Reactivate ${t.name}?',
    )) {
      return;
    }
    await _run(t.id, () async {
      await _tutorRepository.updateTutorStatus(
        tutorId: t.id,
        status: suspending ? AccountStatus.suspended : AccountStatus.active,
      );
      if (suspending) unawaited(AccessCleanup.cancel(t.id));
      return suspending ? '${t.name} suspended.' : '${t.name} reactivated.';
    });
  }

  Future<void> _terminateTutor(TutorAccount t) async {
    final ending = await showDialog<Termination>(
      context: context,
      builder: (_) => TerminateDialog(
        name: t.name,
        consequence:
            'They lose all access. The Principal or Deputy then '
            'holds their files from the Archive.',
      ),
    );
    if (ending == null || !mounted) return;
    await _run(t.id, () async {
      await _exits.terminateTutor(
        t,
        ending.reason,
        ending.note,
        holdFilesNow: false,
      );
      unawaited(AccessCleanup.cancel(t.id));
      return '${t.name} terminated.';
    });
  }

  Future<void> _reinstateTutor(TutorAccount t) async {
    if (!await confirmAction(context, 'Reinstate ${t.name}?')) return;
    await _run(t.id, () async {
      await _exits.reinstateTutor(t.id);
      return '${t.name} reinstated.';
    });
  }

  Widget _trailing(
    String id,
    List<PopupMenuEntry<String>> items,
    void Function(String) onSelected,
  ) {
    if (_busyId == id) {
      return const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (_) => items,
    );
  }

  Widget _staffList(List<StaffAccount> all, bool leading, String? myId) {
    // The Principal and the Directors have their own pages.
    final people = [
      for (final s in all)
        if (s.role != UserRole.director && s.role != UserRole.principal) s,
    ];
    final current = [
      for (final s in people)
        if (s.status != StaffStatus.terminated) s,
    ];
    final gone = [
      for (final s in people)
        if (s.status == StaffStatus.terminated) s,
    ];
    if (people.isEmpty) {
      return const Center(child: Text('No staff yet.'));
    }
    return ListView(
      children: [
        for (final s in current)
          ListTile(
            leading: ProfileAvatar(uid: s.id, name: s.name),
            title: Text(s.name),
            subtitle: Text(
              '${s.positionLabel}\n${s.email}'
              '${s.isActive ? '' : ' · Suspended'}',
            ),
            isThreeLine: true,
            trailing: _trailing(
              s.id,
              [
                PopupMenuItem(
                  value: 'toggle',
                  child: Text(s.isActive ? 'Suspend' : 'Reactivate'),
                ),
                // The Deputy goes through all the Directors, not one.
                if (leading && s.role != UserRole.deputyPrincipal)
                  const PopupMenuItem(
                    value: 'terminate',
                    child: Text('Terminate'),
                  ),
              ],
              (choice) =>
                  choice == 'toggle' ? _toggleStaff(s) : _terminateStaff(s),
            ),
          ),
        if (gone.isNotEmpty) const ListTile(title: Text('Terminated')),
        for (final s in gone)
          ListTile(
            leading: ProfileAvatar(uid: s.id, name: s.name),
            title: Text(s.name),
            subtitle: Text('${s.positionLabel}\n${s.email}'),
            isThreeLine: true,
            trailing: leading && s.role != UserRole.deputyPrincipal
                ? TextButton(
                    onPressed: _busyId == s.id
                        ? null
                        : () => _reinstateStaff(s),
                    child: const Text('Reinstate'),
                  )
                : null,
          ),
      ],
    );
  }

  Widget _tutorList(List<TutorAccount> all, bool leading) {
    final current = [
      for (final t in all)
        if (t.status == AccountStatus.active ||
            t.status == AccountStatus.suspended)
          t,
    ];
    final gone = [
      for (final t in all)
        if (t.status == AccountStatus.terminated) t,
    ];
    if (current.isEmpty && gone.isEmpty) {
      return const Center(child: Text('No tutors yet.'));
    }
    return ListView(
      children: [
        for (final t in current)
          ListTile(
            leading: ProfileAvatar(uid: t.id, name: t.name),
            title: Text(t.name),
            subtitle: Text('${t.email}${t.isActive ? '' : ' · Suspended'}'),
            trailing: _trailing(
              t.id,
              [
                PopupMenuItem(
                  value: 'toggle',
                  child: Text(t.isActive ? 'Suspend' : 'Reactivate'),
                ),
                if (leading)
                  const PopupMenuItem(
                    value: 'terminate',
                    child: Text('Terminate'),
                  ),
              ],
              (choice) =>
                  choice == 'toggle' ? _toggleTutor(t) : _terminateTutor(t),
            ),
          ),
        if (gone.isNotEmpty) const ListTile(title: Text('Terminated')),
        for (final t in gone)
          ListTile(
            leading: ProfileAvatar(uid: t.id, name: t.name),
            title: Text(t.name),
            subtitle: Text(t.email),
            trailing: leading
                ? TextButton(
                    onPressed: _busyId == t.id
                        ? null
                        : () => _reinstateTutor(t),
                    child: const Text('Reinstate'),
                  )
                : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().staffAccount;
    final leading = me?.isLeadingDirector ?? false;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: const DrawerMenuButton(),
          title: const Text('Staff and tutors'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Staff'),
              Tab(text: 'Tutors'),
            ],
          ),
        ),
        drawer: directorDrawer(context, current: 'staff'),
        body: StreamBuilder<List<StaffAccount>>(
          stream: _staff,
          builder: (context, staff) => StreamBuilder<List<TutorAccount>>(
            stream: _tutors,
            builder: (context, tutors) {
              if (staff.hasError || tutors.hasError) {
                return const Center(child: Text('Could not load. Try again.'));
              }
              if (!staff.hasData || !tutors.hasData) {
                return const AppLoadingIndicator();
              }
              return TabBarView(
                children: [
                  _staffList(staff.data!, leading, me?.id),
                  _tutorList(tutors.data!, leading),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
