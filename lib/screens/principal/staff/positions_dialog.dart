import 'package:material_ui/material_ui.dart';
import '../../../core/constants/position_suggestions.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/staff_position.dart';
import '../../../data/repositories/staff_position_repository.dart';
import '../../../widgets/common/app_error_display.dart';

part 'positions_actions.dart';

/// The custom positions shown on the Staff screen before sign-in.
class PositionsDialog extends StatefulWidget {
  final StaffPositionRepository repository;
  const PositionsDialog({super.key, required this.repository});

  @override
  State<PositionsDialog> createState() => _PositionsDialogState();
}

class _PositionsDialogState extends State<PositionsDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  AppFailure? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _addSuggestion(String title) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.addPosition(title);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Positions'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Shown on the Staff screen before sign-in. Principal, Deputy '
              'Principal, Registrar and Bursar are always there.',
              style: TextStyle(fontSize: 12, color: AppColors.textMid),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: StreamBuilder<List<StaffPosition>>(
                stream: widget.repository.watchCustomPositions(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('Could not load positions.');
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final positions = snapshot.data!;
                  if (positions.isEmpty) {
                    return const Text('No custom positions yet.');
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: positions.length,
                    itemBuilder: (context, i) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(positions[i].title),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Remove',
                        onPressed: _busy ? null : () => _remove(positions[i]),
                      ),
                    ),
                  );
                },
              ),
            ),
            StreamBuilder<List<StaffPosition>>(
              stream: widget.repository.watchCustomPositions(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox.shrink();
                final have = {
                  for (final p in snapshot.data!) p.title.toLowerCase(),
                };
                final remaining = [
                  for (final t in suggestedPositions)
                    if (!have.contains(t.toLowerCase())) t,
                ];
                if (remaining.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    const Text(
                      'Suggestions (tap to add)',
                      style: TextStyle(fontSize: 12, color: AppColors.textMid),
                    ),
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 100),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 6,
                          children: [
                            for (final t in remaining)
                              ActionChip(
                                label: Text(t),
                                onPressed: _busy
                                    ? null
                                    : () => _addSuggestion(t),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'New position (e.g. Askari)',
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle),
                  tooltip: 'Add',
                  onPressed: _busy ? null : _add,
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              AppInlineError(failure: _error!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
