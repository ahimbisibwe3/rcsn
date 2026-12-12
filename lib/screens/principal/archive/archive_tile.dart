import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/termination.dart';
import '../../public/public_post_widgets.dart';

/// One terminated person in the Archive.
class ArchiveTile extends StatelessWidget {
  final String name;
  final String detail;
  final Termination? termination;
  final bool canManage;
  /// Null when the viewer cannot reinstate: only the Leading Director does.
  final Future<void> Function()? onReinstate;
  final Future<void> Function() onClear;

  /// Tutors only: moves any files still in their name to the school.
  final Future<void> Function()? onHoldFiles;

  const ArchiveTile({
    super.key,
    required this.name,
    required this.detail,
    required this.termination,
    required this.canManage,
    this.onReinstate,
    required this.onClear,
    this.onHoldFiles,
  });

  Future<void> _act(BuildContext context, String choice) async {
    final messenger = ScaffoldMessenger.of(context);
    final String title;
    final String body;
    final Future<void> Function() action;
    final String done;
    switch (choice) {
      case 'reinstate':
        title = 'Reinstate $name?';
        body = 'They can sign in again as a new person: earlier assignments '
            'and files are not given back.';
        action = onReinstate!;
        done = '$name reinstated.';
      case 'clear':
        title = 'Clear $name from the Archive?';
        body = 'The record is removed for good. This cannot be undone.';
        action = onClear;
        done = 'Record cleared.';
      default:
        title = 'Hold the files of $name?';
        body = 'Files still in their name pass to the school.';
        action = onHoldFiles!;
        done = 'Files held by the school.';
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ending = termination;
    return ListTile(
      title: Text(name),
      subtitle: Text(
        [
          detail,
          if (ending != null)
            '${ending.reason.label}'
                '${ending.at == null ? '' : ' · ${formatPostDate(ending.at)}'}',
          if (ending != null && ending.note.isNotEmpty) ending.note,
        ].join('\n'),
      ),
      trailing: !canManage
          ? null
          : PopupMenuButton<String>(
              onSelected: (choice) => _act(context, choice),
              itemBuilder: (_) => [
                if (onReinstate != null)
                  const PopupMenuItem(
                    value: 'reinstate',
                    child: Text('Reinstate'),
                  ),
                if (onHoldFiles != null)
                  const PopupMenuItem(
                    value: 'hold',
                    child: Text('Hold files'),
                  ),
                const PopupMenuItem(value: 'clear', child: Text('Clear')),
              ],
            ),
    );
  }
}
