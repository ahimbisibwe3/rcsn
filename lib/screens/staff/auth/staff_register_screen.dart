import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/phone_number.dart';
import '../../../core/constants/position_suggestions.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/staff_application.dart';
import '../../../data/repositories/staff_position_repository.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/auth_scaffold.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'position_picker.dart';

/// Staff apply for themselves. Nothing is granted: the Principal or Deputy
/// approves, then assigns any roles.
class StaffRegisterScreen extends StatefulWidget {
  const StaffRegisterScreen({super.key});

  @override
  State<StaffRegisterScreen> createState() => _StaffRegisterScreenState();
}

class _StaffRegisterScreenState extends State<StaffRegisterScreen> {
  static const _other = 'Other';

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _title = TextEditingController();
  final _description = TextEditingController();

  List<String> _positions = _listed(suggestedPositions, const []);
  String? _selected;
  bool _submitting = false;
  AppFailure? _error;

  @override
  void initState() {
    super.initState();
    _loadPositions();
    // Continuing after Google: the name Google has is a good start.
    final auth = context.read<AuthProvider>();
    if (auth.needsRegistration) {
      _name.text = auth.firebaseUser?.displayName?.trim() ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name, _email, _phone, _password, _confirm, _title, _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The suggestions, the school's own positions and Tutor, without repeats,
  /// in alphabetical order. Senior titles are never listed.
  static List<String> _listed(
    Iterable<String> suggestions,
    Iterable<String> custom,
  ) {
    final all = <String, String>{
      for (final t in [...suggestions, tutorPosition, ...custom])
        if (!StaffApplication.isSeniorTitle(t)) t.toLowerCase(): t,
    };
    return all.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// The school's own positions join the suggestions, without repeats.
  Future<void> _loadPositions() async {
    try {
      final custom = await StaffPositionRepository().fetchCustomPositions();
      final list = _listed(suggestedPositions, [for (final p in custom) p.title]);
      if (mounted) setState(() => _positions = list);
    } catch (_) {
      // The suggestions are enough.
    }
  }

  bool get _isOther => _selected == _other;

  /// Tutor picked from the list, or "tutor" typed under Other.
  bool get _isTutor =>
      _selected == tutorPosition || (_isOther && isTutorTitle(_title.text));

  /// Signed in with Google already: no email or password to type.
  bool get _google => context.read<AuthProvider>().needsRegistration;

  Future<void> _cancelGoogle() async {
    await context.read<AuthProvider>().signOut();
    if (mounted) context.go(AppRoutes.welcome);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_google && _password.text != _confirm.text) {
      setState(() => _error = const UnknownFailure('Passwords do not match.'));
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final auth = context.read<AuthProvider>();
      if (_google) {
        await auth.completeGoogleRegistration(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          position: _isOther ? _title.text.trim() : _selected!,
          description: _isOther ? _description.text.trim() : '',
          isOther: _isOther,
          asTutor: _isTutor,
        );
      } else if (_isTutor) {
        // A tutor keeps a record of their own (subjects, files) behind the
        // same form.
        await auth.registerTutor(
          name: _name.text.trim(),
          email: _email.text.trim(),
          phone: _phone.text.trim(),
          password: _password.text,
        );
      } else {
        await auth.registerApplicant(
          name: _name.text.trim(),
          email: _email.text.trim(),
          phone: _phone.text.trim(),
          password: _password.text,
          position: _isOther ? _title.text.trim() : _selected!,
          description: _isOther ? _description.text.trim() : '',
          isOther: _isOther,
        );
      }
      // The router moves to the waiting screen.
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _required(String? v, [int min = 2]) =>
      (v == null || v.trim().length < min) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final google = context.watch<AuthProvider>().needsRegistration;
    final googleEmail = context.read<AuthProvider>().firebaseUser?.email ?? '';
    // Step 1: pick the position. Step 2: the form for it.
    if (_selected == null) {
      return AuthScaffold(
        title: 'Create account',
        child: PositionPicker(
          positions: _positions,
          otherLabel: _other,
          onSelected: (p) => setState(() => _selected = p),
        ),
      );
    }

    return AuthScaffold(
      title: 'Create account',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isOther ? 'Register as staff' : 'Register as $_selected',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed:
                    _submitting ? null : () => setState(() => _selected = null),
                child: const Text('Change position'),
              ),
            ),
            const SizedBox(height: 4),
            AppTextField(
              controller: _name,
              label: 'Full name',
              validator: _required,
            ),
            const SizedBox(height: 12),
            if (google)
              Text('Signed in with Google as $googleEmail.')
            else
              AppTextField(
                controller: _email,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
                validator: (v) => (v == null || !v.contains('@'))
                    ? 'Enter a valid email'
                    : null,
              ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _phone,
              label: 'Phone',
              keyboardType: TextInputType.phone,
              validator: validatePhone,
            ),
            if (_isOther) ...[
              const SizedBox(height: 12),
              AppTextField(
                controller: _title,
                label: 'Your job title',
                validator: (v) {
                  if (_required(v) != null) return 'Required';
                  if (StaffApplication.isSeniorTitle(v!)) {
                    return 'The Principal adds that position';
                  }
                  return v.trim().length > 60 ? 'At most 60 characters' : null;
                },
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _description,
                label: 'Short description of your duties',
                validator: (v) {
                  if (_required(v, 5) != null) return 'Required';
                  return v!.length > 500 ? 'At most 500 characters' : null;
                },
              ),
            ],
            if (!google) ...[
              const SizedBox(height: 12),
              AppTextField(
                controller: _password,
                label: 'Password',
                obscureText: true,
                validator: (v) => (v == null || v.length < 6)
                    ? 'At least 6 characters'
                    : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _confirm,
                label: 'Confirm password',
                obscureText: true,
                error: _error,
                validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
              ),
            ] else if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!.message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Text('Send application'),
            ),
            if (google)
              TextButton(
                onPressed: _submitting ? null : _cancelGoogle,
                child: const Text('Cancel and sign out'),
              ),
          ],
        ),
      ),
    );
  }
}
