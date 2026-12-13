import 'student_notice_compose_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/errors/app_failure.dart';
import '../../core/constants/user_role.dart';
import '../../core/router/app_routes.dart';
import '../../data/models/notice.dart';
import '../../data/repositories/notice_repository.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common/app_empty_state.dart';
import '../../widgets/common/app_error_display.dart';
import '../../widgets/common/app_loading_indicator.dart';

/// The signed-in person's notices, newest first. Opening one marks it read.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  final _repository = NoticeRepository();
  late final _notices = _repository.watchMine();

  Future<void> _open(Notice notice) async {
    if (!notice.isRead) {
      try {
        await _repository.markRead(notice.id);
      } on AppFailure {
        // Reading still works; it will show as unread until it saves.
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(notice.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${notice.kindLabel} · ${_when(notice.createdAt)}'
                '${notice.fromName.isEmpty ? '' : ' · ${notice.fromName}'}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              Text(notice.body),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _when(DateTime time) => DateFormat('d MMM yyyy, HH:mm').format(time);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final role = auth.resolvedRole;
    final canSend = auth.isUsableTutorSession ||
        (auth.isUsableStaffSession &&
            [
              UserRole.principal,
              UserRole.deputyPrincipal,
              UserRole.registrar,
              UserRole.bursar,
            ].contains(role));
    return StreamBuilder<List<Notice>>(
      stream: _notices,
      builder: (context, snapshot) {
        final notices = snapshot.data ?? const <Notice>[];
        final unread = notices.where((n) => !n.isRead).toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Notices'),
            actions: [
              if (auth.isUsableStaffSession &&
                  (role == UserRole.director || role == UserRole.principal))
                IconButton(
                  tooltip: 'Notice to students',
                  icon: const Icon(Icons.campaign_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const StudentNoticeComposeScreen(),
                    ),
                  ),
                ),
              if (canSend)
                IconButton(
                  tooltip: 'New notification',
                  icon: const Icon(Icons.edit_notifications_outlined),
                  onPressed: () => context.push(AppRoutes.notificationCompose),
                ),
              if (unread.isNotEmpty)
                TextButton(
                  onPressed: () => _repository.markAllRead(unread),
                  child: const Text('Mark all read'),
                ),
            ],
          ),
          body: _body(snapshot, notices),
        );
      },
    );
  }

  Widget _body(AsyncSnapshot<List<Notice>> snapshot, List<Notice> notices) {
    if (snapshot.hasError) {
      return AppErrorDisplay(failure: UnknownFailure(snapshot.error.toString()));
    }
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const AppLoadingIndicator();
    }
    if (notices.isEmpty) {
      return const AppEmptyState(
        icon: Icons.notifications_none,
        title: 'No notices',
        message: 'Messages for you from the school will appear here.',
      );
    }
    return ListView.separated(
      itemCount: notices.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final n = notices[index];
        return ListTile(
          leading: Icon(
            n.sensitive
                ? Icons.lock_outline
                : n.isRead
                    ? Icons.notifications_none
                    : Icons.notifications_active,
          ),
          title: Text(
            n.title,
            style: TextStyle(
              fontWeight: n.isRead ? FontWeight.normal : FontWeight.bold,
            ),
          ),
          subtitle: Text(
            n.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            DateFormat('d MMM').format(n.createdAt),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          onTap: () => _open(n),
        );
      },
    );
  }
}
