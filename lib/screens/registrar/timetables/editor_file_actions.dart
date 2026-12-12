// ignore_for_file: invalid_use_of_protected_member

part of 'timetable_editor_screen.dart';

extension _EditorFileActions on _TimetableEditorScreenState {
  Future<void> _editDetails() async {
    final updated = await showDialog<Timetable>(
      context: context,
      builder: (_) => DetailsDialog(timetable: _tt!),
    );
    if (updated != null && mounted) _apply(updated);
  }

  Future<void> _editFootnotes() async {
    final controller =
        TextEditingController(text: _tt!.footnotes.join('\n'));
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Footnotes'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            helperText: 'One footnote per line',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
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
    if (text == null || !mounted) return;
    final notes = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(Timetable.maxFootnotes)
        .toList();
    _apply(_tt!.copyWith(footnotes: notes));
  }

  Future<bool> _save() async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await _repository.save(_tt!);
      if (mounted) setState(() => _dirty = false);
      _snack('Saved.');
      return true;
    } on SentForApproval catch (e) {
      // Queued: the editor holds nothing more to save.
      if (mounted) setState(() => _dirty = false);
      _snack(e.message);
      return false;
    } on AppFailure catch (e) {
      _snack(e.message);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _togglePublish() async {
    final tt = _tt!;
    if (_dirty && !await _save()) return;
    final target =
        tt.isPublished ? TimetableStatus.draft : TimetableStatus.published;
    try {
      await _repository.setStatus(tt.id, target);
      if (!mounted) return;
      setState(() => _tt = _tt!.copyWith(status: target));
      _snack(target == TimetableStatus.published
          ? 'Published. It is now visible to its audience.'
          : 'Unpublished. It is a draft again.');
    } on AppFailure catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this timetable?'),
        content: const Text('This cannot be undone.'),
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
    if (confirmed != true) return;
    try {
      await _repository.delete(_tt!.id);
      if (!mounted) return;
      setState(() => _dirty = false);
      context.pop();
    } on AppFailure catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text('Save your changes before leaving?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('stay'),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'save') {
      if (await _save() && mounted) context.pop();
    } else if (choice == 'discard') {
      setState(() => _dirty = false);
      context.pop();
    }
  }
}
