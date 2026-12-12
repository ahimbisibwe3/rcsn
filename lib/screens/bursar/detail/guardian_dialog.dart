import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/app_text_field.dart';

class GuardianDialog extends StatefulWidget {
  final FeeRepository repository;
  final String paymentNumber;
  final List<String> names;
  const GuardianDialog({super.key, 
    required this.repository,
    required this.paymentNumber,
    required this.names,
  });

  @override
  State<GuardianDialog> createState() => _GuardianDialogState();
}

class _GuardianDialogState extends State<GuardianDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _fields = [
    for (var i = 0; i < 2; i++)
      TextEditingController(
        text: i < widget.names.length ? widget.names[i] : '',
      ),
  ];
  AppFailure? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.setGuardians(
        widget.paymentNumber,
        [for (final c in _fields) c.text],
      );
      if (mounted) Navigator.of(context).pop();
    } on SentForApproval catch (e) {
      // Queued, not an error: close, so it cannot be sent twice.
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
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
    return AlertDialog(
      title: const Text('Parent or guardian'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(
                controller: _fields[0],
                label: 'Full names',
                validator: (v) {
                  final length = (v ?? '').trim().length;
                  return length < 2 || length > 100
                      ? 'Enter the full names'
                      : null;
                },
              ),
              AppTextField(
                controller: _fields[1],
                label: 'Second person (optional)',
                validator: (v) => (v ?? '').trim().length > 100
                    ? 'At most 100 characters'
                    : null,
              ),
              if (_error != null) AppInlineError(failure: _error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
