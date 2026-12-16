part of 'student_sign_in_view.dart';

extension _SignInFields on _StudentSignInViewState {
  List<Widget> _fields(AuthProvider auth, bool isBusy) {
    return [
      AppTextField(
        controller: _email,
        label: 'Email',
        keyboardType: TextInputType.emailAddress,
        validator: (v) =>
            (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
      ),
      const SizedBox(height: 16),
      AppTextField(
        controller: _password,
        label: 'Password',
        obscureText: true,
        error: _creating ? null : auth.lastError,
        validator: (v) {
          if (v == null || v.isEmpty) return 'Required';
          if (_creating && v.length < 8) {
            return 'Use at least 8 characters';
          }
          return null;
        },
      ),
      if (_creating) ...[
        const SizedBox(height: 16),
        AppTextField(
          controller: _confirm,
          label: 'Confirm password',
          obscureText: true,
          error: auth.lastError,
          validator: (v) =>
              v != _password.text ? 'The passwords do not match' : null,
        ),
      ] else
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
