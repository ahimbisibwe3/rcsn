import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/services/auth_service.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../start/student_pin_views.dart';

/// Change PIN: sign in again (password, or the Google picker), then a new PIN
/// twice. The server refuses a change without a sign-in in the last 5 minutes.
class ChangePinDialog extends StatefulWidget {
  const ChangePinDialog({super.key});

  @override
  State<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<ChangePinDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _pin = TextEditingController();
  final _again = TextEditingController();
  final _auth = AuthService();
  bool _busy = false;
  AppFailure? _error;

  @override
  void dispose() {
    _password.dispose();
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final student = context.read<StudentProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await _auth.reauthenticate(password: _password.text);
      if (!signedIn) {
        // The Google picker was closed.
        if (mounted) setState(() => _busy = false);
        return;
      }
      final changed = await student.changePin(_pin.text);
      if (!mounted) return;
      if (changed) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() {
        _busy = false;
        _error = student.lastError;
      });
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final usesPassword = _auth.signedInWithPassword;
    return AlertDialog(
      title: const Text('Change PIN'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                usesPassword
                    ? 'Type your password to continue.'
                    : 'You will be asked to choose your Google account again.',
              ),
              if (usesPassword) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                  validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                ),
              ],
              const SizedBox(height: 12),
              PinField(controller: _pin, label: 'New PIN', validator: sixDigits),
              const SizedBox(height: 12),
              PinField(
                controller: _again,
                label: 'Enter the new PIN again',
                validator: (v) => v != _pin.text ? 'The PINs do not match' : null,
              ),
              if (_error != null) AppInlineError(failure: _error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: const Text('Change PIN'),
        ),
      ],
    );
  }
}
