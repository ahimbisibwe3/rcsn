import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../core/errors/app_failure.dart';
import '../../core/utils/student_number.dart';
import '../../data/models/discipline_case.dart';
import '../../data/models/student_record.dart';
import '../../data/repositories/discipline_report_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../widgets/common/app_error_display.dart';
import '../../widgets/forms/date_field.dart';

/// Finds a student by number and logs a case against them. Pops true once
/// sent.
class ReportDialog extends StatefulWidget {
  final DisciplineReportRepository repository;
  final String name;
  final String role;

  const ReportDialog({
    super.key,
    required this.repository,
    required this.name,
    required this.role,
  });

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _date = TextEditingController(
    text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
  );
  final _offence = TextEditingController();
  final _action = TextEditingController();
  StudentRecord? _student;
  bool _busy = false;
  AppFailure? _error;

  @override
  void dispose() {
    _number.dispose();
    _date.dispose();
    _offence.dispose();
    _action.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on AppFailure catch (e) {
      _error = e;
    } catch (_) {
      _error = const UnknownFailure('Something went wrong. Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _find() => _run(() async {
        final problem = StudentNumber.basicError(_number.text);
        if (problem != null) throw UnknownFailure(problem);
        _student = await StudentRepository().findByStudentNumber(_number.text);
        if (_student == null) {
          throw const UnknownFailure('No student has this number.');
        }
      });

  Future<void> _send() async {
    final student = _student;
    if (student == null || !_form.currentState!.validate()) return;
    await _run(() async {
      await widget.repository.submit(
        studentNumber: student.studentNumber,
        studentName: student.name,
        date: _date.text,
        offence: _offence.text.trim(),
        action: _action.text.trim(),
        name: widget.name,
        role: widget.role,
      );
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final student = _student;
    return AlertDialog(
      title: const Text('Report a case'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _number,
              decoration: InputDecoration(
                labelText: 'Student number',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: 'Find student',
                  onPressed: _busy ? null : _find,
                ),
              ),
              // A changed number needs looking up again.
              onChanged: (_) => setState(() => _student = null),
              onFieldSubmitted: (_) => _find(),
            ),
            if (student != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person),
                title: Text(student.name),
              ),
              DateField(controller: _date, label: 'Date'),
              TextFormField(
                controller: _offence,
                decoration: const InputDecoration(labelText: 'Offence'),
                maxLength: DisciplineCase.maxText,
                minLines: 1,
                maxLines: 4,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Describe the offence' : null,
              ),
              TextFormField(
                controller: _action,
                decoration:
                    const InputDecoration(labelText: 'Action taken (if any)'),
                maxLength: DisciplineCase.maxText,
                minLines: 1,
                maxLines: 4,
              ),
              const Text('You cannot change a report after sending it.'),
            ],
            if (_error != null) AppInlineError(failure: _error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy || student == null ? null : _send,
          child: const Text('Send'),
        ),
      ],
    );
  }
}
