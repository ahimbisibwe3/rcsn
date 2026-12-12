// ignore_for_file: invalid_use_of_protected_member

part of 'timetable_editor_screen.dart';

/// Always-visible controls under the grid: add or delete rows and columns,
/// and the footnotes.
extension _EditorStructureBar on _TimetableEditorScreenState {
  Widget _barButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    );
  }

  Widget _barMenu({
    required IconData icon,
    required String label,
    required List<(String, VoidCallback)> items,
  }) {
    return PopupMenuButton<int>(
      tooltip: label,
      onSelected: (i) => items[i].$2(),
      itemBuilder: (_) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem<int>(value: i, child: Text(items[i].$1)),
      ],
      child: IgnorePointer(
        child: _barButton(icon: icon, label: label, onPressed: () {}),
      ),
    );
  }

  Widget _structureBar(Timetable tt) {
    final range = _range;
    final rowsWord = range.rowCount > 1 ? 'rows' : 'row';
    final colsWord = range.colCount > 1 ? 'columns' : 'column';
    return Material(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _barMenu(
                  icon: Icons.add,
                  label: 'Add row',
                  items: [
                    ('Above the selection', () => _insertRow(below: false)),
                    ('Below the selection', () => _insertRow(below: true)),
                  ],
                ),
                _barButton(
                  icon: Icons.delete_outline,
                  label: 'Delete $rowsWord',
                  onPressed: _deleteRows,
                ),
                _barMenu(
                  icon: Icons.add,
                  label: 'Add column',
                  items: [
                    ('Left of the selection', () => _insertCol(right: false)),
                    ('Right of the selection', () => _insertCol(right: true)),
                  ],
                ),
                _barButton(
                  icon: Icons.delete_outline,
                  label: 'Delete $colsWord',
                  onPressed: _deleteCols,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _footnotePanel(tt),
          ],
        ),
      ),
    );
  }

  Widget _footnotePanel(Timetable tt) {
    final full = tt.footnotes.length >= Timetable.maxFootnotes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Text('Footnotes',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const Spacer(),
            TextButton.icon(
              onPressed: full
                  ? () => _snack(
                      'A timetable can have up to ${Timetable.maxFootnotes} footnotes.')
                  : () => _footnoteDialog(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add footnote'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        if (tt.footnotes.isEmpty)
          const Text('None yet. Students and staff see footnotes under the table.',
              style: TextStyle(fontSize: 12))
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 96),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < tt.footnotes.length; i++)
                    InkWell(
                      onTap: () => _footnoteDialog(index: i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${i + 1}.  ',
                                style: const TextStyle(fontSize: 12)),
                            Expanded(
                              child: Text(tt.footnotes[i],
                                  style: const TextStyle(fontSize: 12)),
                            ),
                            const Icon(Icons.edit_outlined, size: 14),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Add a footnote, or (with [index]) edit or remove one.
  Future<void> _footnoteDialog({int? index}) async {
    final tt = _tt!;
    final at = index;
    final editing = at != null;
    final controller =
        TextEditingController(text: at != null ? tt.footnotes[at] : '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editing ? 'Edit footnote' : 'Add footnote'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          if (editing)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('\u0000remove'),
              child: const Text('Remove'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    final notes = [...tt.footnotes];
    if (result == '\u0000remove') {
      if (at != null) notes.removeAt(at);
    } else {
      final text = result.trim();
      if (text.isEmpty) {
        if (at != null) notes.removeAt(at);
      } else if (at != null) {
        notes[at] = text;
      } else {
        notes.add(text);
      }
    }
    _apply(tt.copyWith(footnotes: notes));
    _focus.requestFocus();
  }
}
