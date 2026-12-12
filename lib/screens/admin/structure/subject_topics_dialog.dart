import 'package:material_ui/material_ui.dart';

/// Edits subject topics; returns the list, or null.
class SubjectTopicsDialog extends StatefulWidget {
  final String subjectName;
  final List<String> topics;

  const SubjectTopicsDialog({
    super.key,
    required this.subjectName,
    required this.topics,
  });

  /// The rules allow at most this many topics in a subject.
  static const int maxTopics = 50;

  /// A readable limit for one topic name.
  static const int maxLength = 80;

  @override
  State<SubjectTopicsDialog> createState() => _SubjectTopicsDialogState();
}

class _SubjectTopicsDialogState extends State<SubjectTopicsDialog> {
  final _controller = TextEditingController();
  late final List<String> _topics = [...widget.topics];
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    if (_topics.contains(text)) {
      setState(() => _error = 'That topic is already in the list.');
      return;
    }
    if (_topics.length >= SubjectTopicsDialog.maxTopics) {
      setState(() => _error =
          'A subject can have at most ${SubjectTopicsDialog.maxTopics} topics.');
      return;
    }
    setState(() {
      _topics.add(text);
      _controller.clear();
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Topics: ${widget.subjectName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Split the subject into topics so more than one tutor can '
              'share it, each covering different topics. Leave this empty '
              'if one tutor teaches the whole subject.',
            ),
            const SizedBox(height: 12),
            if (_topics.isEmpty)
              const Text(
                'No topics yet.',
                style: TextStyle(color: Colors.grey),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final t in _topics)
                    Chip(
                      label: Text(t),
                      onDeleted: () => setState(() => _topics.remove(t)),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    maxLength: SubjectTopicsDialog.maxLength,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: InputDecoration(
                      labelText: 'Add a topic',
                      errorText: _error,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Add topic',
                  icon: const Icon(Icons.add),
                  onPressed: _add,
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_topics),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
