import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/student_number.dart';
import '../../../data/services/student_account_api.dart';
import '../../../providers/student_provider.dart';
import '../../../widgets/common/auth_scaffold.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'student_start_widgets.dart';

part 'student_claim_view_pick_date.dart';

/// Student number, full names and date of birth. If all three match, the
/// record is shown to confirm. A mismatch gives one message that never says
/// which part was wrong.
class StudentClaimView extends StatefulWidget {
  const StudentClaimView({super.key});

  @override
  State<StudentClaimView> createState() => _StudentClaimViewState();
}

class _StudentClaimViewState extends State<StudentClaimView> {
  final _formKey = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _names = TextEditingController();
  final _dob = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    _names.dispose();
    _dob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final student = context.watch<StudentProvider>();
    final error = student.lastError;
    // The one generic mismatch message (never says which part was wrong).
    final mismatch = error is StudentAccountFailure && error.status == 403;

    return AuthScaffold(
      title: 'RCSN Student Access',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StartHeading('Your student details'),
            const SizedBox(height: 8),
            const Text(
              'Enter the student number the Registrar gave you, your full '
              'names and your date of birth.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            AppTextField(
              controller: _number,
              label: 'Student number',
              validator: (v) => StudentNumber.basicError(v ?? ''),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _names,
              label: 'Full names',
              validator: (v) => (v == null || v.trim().split(RegExp(r'\s+')).length < 2)
                  ? 'Enter your full names'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _dob,
              readOnly: true,
              onTap: _pickDate,
              decoration: const InputDecoration(
                labelText: 'Date of birth',
                suffixIcon: Icon(Icons.calendar_today),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Choose your date of birth' : null,
            ),
            if (student.lastError != null) StartError(student.lastError!),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: student.isBusy ? null : _submit,
              child: const Text('Continue'),
            ),
            if (mismatch)
              OutlinedButton(
                onPressed: student.isBusy ? null : _askRegistrar,
                child: const Text('Ask the Registrar to check'),
              ),
            TextButton(
              onPressed: student.isBusy ? null : student.cancelClaim,
              child: const Text('Back'),
            ),
          ],
        ),
      ),
    );
  }
}
