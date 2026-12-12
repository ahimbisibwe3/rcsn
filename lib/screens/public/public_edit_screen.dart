import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/errors/app_failure.dart';
import '../../data/models/public_post.dart';
import '../../data/repositories/public_post_history.dart';
import '../../widgets/common/app_error_display.dart';
import 'public_post_widgets.dart';

/// Edit own post text; pops true when saved.
class PublicEditScreen extends StatefulWidget {
  final PublicPost post;

  const PublicEditScreen({super.key, required this.post});

  @override
  State<PublicEditScreen> createState() => _PublicEditScreenState();
}

class _PublicEditScreenState extends State<PublicEditScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.post.title);
  late final _body = TextEditingController(text: widget.post.body);
  late final _media = TextEditingController(text: widget.post.mediaUrl);
  late PublicCategory _category = widget.post.category;
  late DateTime? _eventDate = widget.post.eventDate;
  bool _busy = false;
  AppFailure? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _media.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 5);
    final last = DateTime(now.year + 5);
    final current = _eventDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate:
          current.isBefore(first) || current.isAfter(last) ? now : current,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null && mounted) setState(() => _eventDate = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_category == PublicCategory.event && _eventDate == null) {
      setState(() => _error =
          const UnknownFailure('Pick the date of the event.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await PublicPostHistoryRepository().edit(
        widget.post,
        title: _title.text.trim(),
        body: _body.text.trim(),
        category: _category,
        eventDate: _category == PublicCategory.event ? _eventDate : null,
        mediaUrl: _media.text.trim(),
      );
      if (mounted) context.pop(true);
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // A gallery post needs files, and files cannot be added here.
    final categories = [
      for (final c in PublicCategory.values)
        if (c != PublicCategory.gallery || widget.post.attachments.isNotEmpty)
          c,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Edit post')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DropdownButtonFormField<PublicCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final c in categories)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (c) => setState(() => _category = c ?? _category),
            ),
            TextFormField(
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v ?? '').trim().length < 3
                  ? 'Enter a title (at least 3 characters)'
                  : null,
            ),
            TextFormField(
              controller: _body,
              minLines: 4,
              maxLines: 10,
              maxLength: 5000,
              decoration: const InputDecoration(labelText: 'Details'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter some details' : null,
            ),
            if (_category == PublicCategory.event)
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickDate,
                icon: const Icon(Icons.event),
                label: Text(_eventDate == null
                    ? 'Pick the event date'
                    : 'Event date: ${formatPostDate(_eventDate)}'),
              ),
            TextFormField(
              controller: _media,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Video or audio link (optional)',
              ),
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isEmpty ||
                        (value.startsWith('https://') && value.length <= 500)
                    ? null
                    : 'Use a link starting with https://';
              },
            ),
            if (_error != null) AppInlineError(failure: _error!),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving...' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
