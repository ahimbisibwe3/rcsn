part of 'student_pin_views.dart';

/// A 6 digit PIN box, hidden as it is typed.
class PinField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;

  const PinField({
    super.key,
    required this.controller,
    required this.label,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: true,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      decoration: InputDecoration(labelText: label),
      validator: validator,
    );
  }
}

class _StudentEnterPinViewState extends State<StudentEnterPinView> {
  final _formKey = GlobalKey<FormState>();
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    await context.read<StudentProvider>().submitPin(_pin.text);
    if (mounted) _pin.clear();
  }

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>();
    return AuthScaffold(
      title: 'RCSN Student Access',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StartHeading('Enter your PIN'),
            const SizedBox(height: 24),
            PinField(controller: _pin, label: 'PIN', validator: sixDigits),
            if (student.lastError != null) StartError(student.lastError!),
            if (student.isLocked && student.lastError == null) ...[
              const SizedBox(height: 8),
              const Text(
                'Too many tries. Try again in 15 minutes, or contact the '
                'Registrar.',
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: student.isBusy ? null : _submit,
              child: const Text('Continue'),
            ),
            TextButton(
              onPressed: student.isBusy ? null : student.startPinReset,
              child: const Text('Forgot PIN?'),
            ),
            const StudentSignOutButton(),
          ],
        ),
      ),
    );
  }
}
