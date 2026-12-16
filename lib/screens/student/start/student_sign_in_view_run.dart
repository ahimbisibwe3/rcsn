// ignore_for_file: invalid_use_of_protected_member
part of 'student_sign_in_view.dart';

extension _StudentSignInViewStateRun on _StudentSignInViewState {
  Future<void> _run(Future<void> Function(AuthProvider auth) action) async {
    setState(() => _busy = true);
    try {
      await action(context.read<AuthProvider>());
    } on AppFailure catch (_) {
      // Already in lastError.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _email.text.trim();
    final password = _password.text;
    await _run(
      (auth) => _creating
          ? auth.registerStudentAccount(email: email, password: password)
          : auth.signIn(
              email: email,
              password: password,
              door: LoginDoor.student,
            ),
    );
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (!email.contains('@')) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter your email above first.')),
      );
      return;
    }
    try {
      await context.read<AuthProvider>().sendPasswordReset(email);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'If an account exists for that email, a reset link is on its way.',
          ),
        ),
      );
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}
