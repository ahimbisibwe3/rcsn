import 'package:material_ui/material_ui.dart';

import '../../../data/models/student_record.dart';
import '../../../data/models/student_status.dart';

/// What the Registrar recorded for a status that needs it. A status that needs
/// nothing gets an empty one.
class StatusDetails {
  /// UHPAB letter that allows a transfer out.
  final String? transferLetter;

  /// Why a student is on leave, and for how many semesters.
  final String? leaveReason;
  final int? leaveSemesters;

  const StatusDetails({
    this.transferLetter,
    this.leaveReason,
    this.leaveSemesters,
  });

  /// Longest leave the rules accept.
  static const int maxLeaveSemesters = 8;

  /// Null when [value] is acceptable; otherwise what is wrong.
  static String? checkLetter(String value) {
    final v = value.trim();
    if (v.length < 2) return 'Enter the letter reference.';
    if (v.length > 100) return 'Keep it under 100 characters.';
    return null;
  }

  static String? checkReason(String value) {
    final v = value.trim();
    if (v.length < 2) return 'Enter the reason.';
    if (v.length > 300) return 'Keep it under 300 characters.';
    return null;
  }

  /// Null when [value] is a whole number from 1 to [maxLeaveSemesters].
  static String? checkSemesters(String value) {
    final n = int.tryParse(value.trim());
    if (n == null || n < 1 || n > maxLeaveSemesters) {
      return 'Enter 1 to $maxLeaveSemesters semesters.';
    }
    return null;
  }
}

/// Asks for what [status] needs recorded. Null when the Registrar cancels.
Future<StatusDetails?> askStatusDetails(
  BuildContext context,
  StudentRecord student,
  StudentStatus status,
) {
  if (!status.needsDetails) return Future.value(const StatusDetails());
  return showDialog<StatusDetails>(
    context: context,
    builder: (_) => _StatusDetailsDialog(student: student, status: status),
  );
}

class _StatusDetailsDialog extends StatefulWidget {
  final StudentRecord student;
  final StudentStatus status;

  const _StatusDetailsDialog({required this.student, required this.status});

  @override
  State<_StatusDetailsDialog> createState() => _StatusDetailsDialogState();
}

class _StatusDetailsDialogState extends State<_StatusDetailsDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  String? _firstError;
  String? _secondError;

  bool get _transfer => widget.status == StudentStatus.transferredOut;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _save() {
    if (_transfer) {
      final error = StatusDetails.checkLetter(_first.text);
      if (error != null) {
        setState(() => _firstError = error);
        return;
      }
      Navigator.of(context)
          .pop(StatusDetails(transferLetter: _first.text.trim()));
      return;
    }
    final reasonError = StatusDetails.checkReason(_first.text);
    final countError = StatusDetails.checkSemesters(_second.text);
    if (reasonError != null || countError != null) {
      setState(() {
        _firstError = reasonError;
        _secondError = countError;
      });
      return;
    }
    Navigator.of(context).pop(StatusDetails(
      leaveReason: _first.text.trim(),
      leaveSemesters: int.parse(_second.text.trim()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_transfer ? 'Transfer out' : 'Put on leave'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _transfer
                  ? '${widget.student.name} needs written UHPAB permission '
                      'to transfer out. Record the letter reference.'
                  : '${widget.student.name} stays at this semester until the '
                      'Registrar brings them back. Record why, and for how '
                      'many semesters.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _first,
              decoration: InputDecoration(
                labelText: _transfer ? 'UHPAB letter reference' : 'Reason',
                errorText: _firstError,
              ),
            ),
            if (!_transfer) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _second,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Number of semesters',
                  errorText: _secondError,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
