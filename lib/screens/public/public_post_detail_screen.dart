import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/constants/user_role.dart';
import '../../core/errors/app_failure.dart';
import '../../core/router/app_routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../data/models/public_post.dart';
import '../../data/repositories/public_post_history.dart';
import '../../providers/auth_provider.dart';
import 'post_attachments.dart';
import 'post_status_note.dart';
import 'public_post_widgets.dart';
import 'remove_post_dialog.dart';

/// One post; owner edits or deletes, Principal level removes. Pops true on
/// change.
class PublicPostDetailScreen extends StatefulWidget {
  final PublicPost post;

  const PublicPostDetailScreen({super.key, required this.post});

  @override
  State<PublicPostDetailScreen> createState() => _PublicPostDetailScreenState();
}

class _PublicPostDetailScreenState extends State<PublicPostDetailScreen> {
  final _repository = PublicPostHistoryRepository();
  bool _busy = false;

  Future<void> _edit() async {
    final saved = await context.push<bool>(
      AppRoutes.publicEdit,
      extra: widget.post,
    );
    // The post shown here is the old one, so go back to a fresh list.
    if (saved == true && mounted) context.pop(true);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this post?'),
        content: const Text(
          'It will no longer be visible in the public space. The school '
          'keeps a record of it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _change(() => _repository.hide(widget.post.id), 'Post deleted.');
  }

  Future<void> _remove(String adminName) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RemovePostDialog(),
    );
    if (!mounted || reason == null) return;
    await _change(
      () => _repository.remove(
        widget.post,
        adminName: adminName,
        reason: reason,
      ),
      'Post removed.',
    );
  }

  Future<void> _change(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
      if (mounted) context.pop(true);
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final auth = context.watch<AuthProvider>();

    final isModerator =
        auth.isUsableStaffSession && auth.resolvedRole!.canModeratePublic;
    final isLogReader =
        auth.isUsableStaffSession && auth.resolvedRole!.canReadPublicLog;
    final isOwner = auth.canPostPublicly &&
        auth.firebaseUser?.uid == post.authorId;
    final live = post.status == PostStatus.published ||
        post.status == PostStatus.pending;
    final canDelete = isOwner &&
        (live || post.status == PostStatus.archived);
    final canRemove = isModerator && post.status != PostStatus.removed;

    return Scaffold(
      appBar: AppBar(
        title: Text(post.category.label),
        actions: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...[
            if (post.wasEdited && (isOwner || isLogReader))
              IconButton(
                icon: const Icon(Icons.history),
                tooltip: 'Earlier versions',
                onPressed: () => context.push(
                  AppRoutes.publicHistory,
                  extra: post,
                ),
              ),
            if (isOwner && live)
              IconButton(
                icon: const Icon(Icons.edit),
                tooltip: 'Edit post',
                onPressed: _edit,
              ),
            if (canDelete)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Delete post',
                onPressed: _delete,
              ),
            if (canRemove)
              IconButton(
                icon: const Icon(Icons.block),
                tooltip: 'Remove post',
                onPressed: () => _remove(auth.staffAccount!.name),
              ),
          ],
        ],
      ),
      body: ListView(
        children: [
          if (postCover(post, height: 240) case final cover?) cover,
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post.title, style: AppTypography.heading2(context)),
                const SizedBox(height: 8),
                Text(
                  '${post.authorName} · ${post.authorRoleLabel}'
                  '${post.createdAt == null ? '' : ' · ${formatPostDate(post.createdAt)}'}',
                  style: AppTypography.caption(context),
                ),
                if (post.wasEdited)
                  Text(
                    'Edited ${formatPostDate(post.editedAt)}',
                    style: AppTypography.caption(context),
                  ),
                if (!post.isPublished)
                  PostStatusNote(post: post),
                if (post.category == PublicCategory.event &&
                    post.eventDate != null) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(Icons.event,
                          size: 20, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text(
                        formatPostDate(post.eventDate),
                        style: AppTypography.heading3(context),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                SelectableText(post.body, style: AppTypography.body(context)),
                PostAttachments(post: post),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
