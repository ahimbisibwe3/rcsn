import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../data/services/notification_api.dart';
import '../../widgets/common/app_empty_state.dart';
import '../../widgets/common/app_error_display.dart';
import '../../widgets/common/app_loading_indicator.dart';

/// Sends an in-app notice and push alert to one active staff member or tutor.
class NotificationComposeScreen extends StatefulWidget {
  const NotificationComposeScreen({super.key});

  @override
  State<NotificationComposeScreen> createState() =>
      _NotificationComposeScreenState();
}

class _NotificationComposeScreenState extends State<NotificationComposeScreen> {
  final _api = NotificationApi();
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  late final Future<List<NotificationRecipient>> _recipients = _api.recipients();
  NotificationRecipient? _recipient;
  bool _sensitive = false;
  bool _sending = false;
  AppFailure? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _api.close();
    super.dispose();
  }

  String _requestId() {
    final random = Random.secure();
    final suffix =
      List.generate(24, (_) => random.nextInt(16).toRadixString(16)).join();
    return '${DateTime.now().microsecondsSinceEpoch}_$suffix';
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final recipient = _recipient;
    if (recipient == null) {
      setState(() => _error = const UnknownFailure('Choose a recipient.'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _api.send(
        requestId: _requestId(),
        toUid: recipient.uid,
        title: _title.text.trim(),
        body: _body.text.trim(),
        sensitive: _sensitive,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification sent.')),
      );
      context.pop(true);
    } on AppFailure catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New notification')),
      body: FutureBuilder<List<NotificationRecipient>>(
        future: _recipients,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorDisplay(
              failure: UnknownFailure(snapshot.error.toString()),
              onRetry: () => setState(() {}),
            );
          }
          final recipients = snapshot.data;
          if (recipients == null) return const AppLoadingIndicator();
          if (recipients.isEmpty) {
            return const AppEmptyState(
              icon: Icons.people_outline,
              title: 'No recipients available',
              message: 'There are no active staff members or tutors to notify.',
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<NotificationRecipient>(
                    initialValue: _recipient,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Recipient'),
                    items: [
                      for (final recipient in recipients)
                        DropdownMenuItem(
                          value: recipient,
                          child: Text('${recipient.name} · ${recipient.role}'),
                        ),
                    ],
                    onChanged: _sending
                        ? null
                        : (value) => setState(() => _recipient = value),
                    validator: (value) =>
                      value == null ? 'Choose a recipient' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _title,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a title'
                        : null,
                  ),
                  TextFormField(
                    controller: _body,
                    minLines: 3,
                    maxLines: 8,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a message'
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sensitive message'),
                    subtitle: const Text(
                      'Push notification previews will hide the message text.',
                    ),
                    value: _sensitive,
                    onChanged: _sending
                        ? null
                        : (value) => setState(() => _sensitive = value),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    AppInlineError(failure: _error!),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send),
                    label: Text(_sending ? 'Sending…' : 'Send notification'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
