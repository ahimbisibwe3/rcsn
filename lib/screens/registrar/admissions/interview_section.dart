import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';

/// The interview result for one application. Admission opens once it is
/// "passed"; the applicant is told either way.
class InterviewSection extends StatefulWidget {
  final AdmissionRecord record;
  final AdmissionApi api;
  final ValueChanged<String> onChanged;

  const InterviewSection({
    super.key,
    required this.record,
    required this.api,
    required this.onChanged,
  });

  @override
  State<InterviewSection> createState() => _InterviewSectionState();
}

class _InterviewSectionState extends State<InterviewSection> {
  late String _result = widget.record.interviewResult;
  late String _note = widget.record.interviewNote;
  AppFailure? _error;
  bool _busy = false;

  Future<void> _record(String result) async {
    var note = '';
    if (result == 'not_admitted') {
      final given = await _askReason();
      if (given == null) return;
      note = given;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.recordInterview(widget.record.id, result, note: note);
      if (!mounted) return;
      setState(() {
        _result = result;
        _note = note;
      });
      widget.onChanged(result);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askReason() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Not admitted'),
        content: TextField(
          controller: controller,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Reason (the applicant sees it)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    return reason == null || reason.length < 2 ? null : reason;
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text('Interview',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Text(switch (_result) {
            'passed' => 'Passed. The applicant has been told.',
            'not_admitted' => 'Not admitted: $_note',
            _ => 'Not recorded yet. Record the result to open admission.',
          }),
          if (widget.record.admittedNumber.isEmpty)
            Wrap(
              spacing: 8,
              children: [
                if (_result != 'passed')
                  ElevatedButton(
                    onPressed: _busy ? null : () => _record('passed'),
                    child: const Text('Passed'),
                  ),
                if (_result != 'not_admitted')
                  OutlinedButton(
                    onPressed: _busy ? null : () => _record('not_admitted'),
                    child: const Text('Not admitted'),
                  ),
              ],
            ),
          if (_error != null) AppInlineError(failure: _error!),
        ],
      );
}
