part of 'student_sign_in_view.dart';

extension _SignInFields on _StudentSignInViewState {
  List<Widget> _fields(AuthProvider auth, bool isBusy) {
    return [
      AppTextField(
        controller: _identifier,
        label: 'Username, email or admission number',
        keyboardType: TextInputType.emailAddress,
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
      const SizedBox(height: 16),
      AppTextField(
        controller: _password,
        label: 'Password',
        obscureText: true,
        error: auth.lastError,
        validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: isBusy ? null : _forgotPassword,
          child: const Text('Forgot password?'),
        ),
      ),
    ];
  }
}
