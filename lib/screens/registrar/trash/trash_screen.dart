import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/semester_end.dart';
import '../../../data/models/trash_item.dart';
import '../../../data/repositories/trash_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/staff/section_drawers.dart';
import 'semester_end_card.dart';

/// What the Registrar deleted (students are never deleted). Restore, delete for
/// good, and set when the semester ends.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final _repository = TrashRepository();
  late final _items = _repository.watchAll();
  final _selected = <String>{};
  String _query = '';
  TrashKind? _kind;
  bool _busy = false;

  List<TrashItem> _shown(List<TrashItem> all) => [
        for (final i in all)
          if ((_kind == null || i.kind == _kind) && i.matches(_query)) i,
      ];

  List<TrashItem> _chosen(List<TrashItem> all) =>
      [for (final i in all) if (_selected.contains(i.id)) i];

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  Future<void> _run(Future<String> Function() work) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      messenger.showSnackBar(SnackBar(content: Text(await work())));
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _selected.clear();
        });
      }
    }
  }

  Future<void> _restore(List<TrashItem> items) => _run(() async {
        final r = await _repository.restoreAll(items);
        if (r.failed.isEmpty) return 'Restored ${r.restored}.';
        return 'Restored ${r.restored}. Could not restore: '
            '${r.failed.join(', ')}.';
      });

  Future<void> _empty(List<TrashItem> items, {required bool everything}) async {
    final ok = await _confirm(
      everything ? 'Empty Trash?' : 'Delete ${items.length} for good?',
      'This cannot be undone. Students are not in Trash and are not affected.',
      'Delete',
    );
    if (!ok) return;
    await _run(() async {
      await _repository.empty(items);
      return 'Deleted ${items.length}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TrashItem>>(
      stream: _items,
      builder: (context, snapshot) {
        final all = snapshot.data;
        final shown = all == null ? const <TrashItem>[] : _shown(all);
        final chosen = all == null ? const <TrashItem>[] : _chosen(all);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Trash'),
            actions: [
              if (all != null && all.isNotEmpty)
                IconButton(
                  tooltip: 'Empty Trash',
                  icon: const Icon(Icons.delete_sweep),
                  onPressed: _busy ? null : () => _empty(all, everything: true),
                ),
            ],
          ),
          drawer: appDrawer(context, current: 'trash'),
          body: snapshot.hasError
              ? const AppErrorDisplay(
                  failure: UnknownFailure('Could not load Trash.'),
                )
              : all == null
                  ? const AppLoadingIndicator()
                  : _list(shown, chosen),
        );
      },
    );
  }

  Widget _list(List<TrashItem> shown, List<TrashItem> chosen) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SemesterEndCard(repository: _repository),
        const SizedBox(height: 16),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search by type, name or date (2026-12)',
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: _kind == null,
              onSelected: (_) => setState(() => _kind = null),
            ),
            for (final k in TrashKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Trash is empty.'),
          )
        else ...[
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() {
                  _selected
                    ..clear()
                    ..addAll(shown.map((i) => i.id));
                }),
                child: const Text('Select all shown'),
              ),
              if (chosen.isNotEmpty)
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Clear'),
                ),
            ],
          ),
          if (chosen.isNotEmpty)
            Row(
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => _restore(chosen),
                  child: Text('Restore (${chosen.length})'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed:
                      _busy ? null : () => _empty(chosen, everything: false),
                  child: Text('Delete for good (${chosen.length})'),
                ),
              ],
            ),
          for (final item in shown)
            CheckboxListTile(
              key: ValueKey(item.id),
              value: _selected.contains(item.id),
              onChanged: _busy
                  ? null
                  : (on) => setState(() {
                        on == true
                            ? _selected.add(item.id)
                            : _selected.remove(item.id);
                      }),
              title: Text(item.label),
              subtitle: Text(
                '${item.kind.label} · deleted '
                '${SemesterEnd.format(item.deletedAt)}',
              ),
            ),
        ],
      ],
    );
  }
}
