import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/fee_view.dart';
import '../../../data/models/student_fee.dart';
import '../../../data/services/fee_lookup_service.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/auth_scaffold.dart';
import '../../../widgets/forms/app_text_field.dart';
import '../../../widgets/forms/date_field.dart';
import 'fee_card.dart';

/// Fees. With [lookup], guardians answer two questions. Nothing saved (shared
/// phones).
class StudentFeesScreen extends StatefulWidget {
  /// True when opened without signing in.
  final bool lookup;

  const StudentFeesScreen({super.key, this.lookup = false});

  @override
  State<StudentFeesScreen> createState() => _StudentFeesScreenState();
}

class _StudentFeesScreenState extends State<StudentFeesScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = FeeLookupService();
  final _code = TextEditingController();
  final _guardian = TextEditingController();
  final _answers = [TextEditingController(), TextEditingController()];
  final List<FeeQuestion?> _questions = [null, null];
  List<FeeView>? _fees;
  AppFailure? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _guardian.dispose();
    for (final answer in _answers) {
      answer.dispose();
    }
    super.dispose();
  }

  Future<void> _show() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _fees = null;
      _error = null;
    });
    try {
      final found = widget.lookup
          ? await _service.withAnswers(_code.text, _guardian.text, {
              for (var i = 0; i < 2; i++) _questions[i]!: _answers[i].text,
            })
          : await _service.forStudent(_code.text);
      if (mounted) setState(() => _fees = found);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String? _required(String? v) =>
      (v ?? '').trim().isEmpty ? 'Required' : null;

  List<Widget> _question(int i) {
    final question = _questions[i];
    return [
      const SizedBox(height: 16),
      DropdownButtonFormField<FeeQuestion>(
        initialValue: question,
        isExpanded: true,
        decoration: InputDecoration(labelText: 'Question ${i + 1}'),
        items: [
          // The other box's choice is left out, so the two always differ.
          for (final q in FeeQuestion.values)
            if (q != _questions[1 - i])
              DropdownMenuItem(value: q, child: Text(q.label)),
        ],
        validator: (q) => q == null ? 'Choose a question' : null,
        onChanged: (q) => setState(() {
          _questions[i] = q;
          _answers[i].clear();
        }),
      ),
      if (question == FeeQuestion.dateOfBirth)
        DateField(controller: _answers[i], label: question!.label)
      else if (question != null)
        AppTextField(
          key: ValueKey(question),
          controller: _answers[i],
          label: question.label,
          validator: _required,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: widget.lookup ? 'Student fees' : 'My fees',
      maxWidth: 560,
      child: Form(
        key: _formKey,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                controller: _code,
                label: 'Payment code',
                validator: (v) => StudentFee.numberError(v ?? ''),
              ),
              if (widget.lookup) ...[
                const SizedBox(height: 12),
                AppTextField(
                  controller: _guardian,
                  label: 'Parent or guardian full names',
                  validator: _required,
                ),
                ..._question(0),
                ..._question(1),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _show,
                child: Text(_busy ? 'Checking…' : 'Show fees'),
              ),
              if (_error != null) AppInlineError(failure: _error!),
              for (final view in _fees ?? <FeeView>[]) FeeCard(view),
            ],
          ),
        ),
    );
  }
}
