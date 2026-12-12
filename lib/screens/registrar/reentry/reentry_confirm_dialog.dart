import 'package:material_ui/material_ui.dart';

import '../../../data/models/intake.dart';
import '../../../data/models/student_record.dart';

/// Asks the Registrar to confirm a re-entry: what the student gets, what
/// starts fresh, and that it cannot be undone. True if they confirm.
Future<bool?> confirmReentry(
  BuildContext context, {
  required StudentRecord student,
  required String number,
  required num set,
  required int year,
  required int semester,
}) =>
    showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Re-enter ${student.name}?'),
        content: Text(
          'They get the new student number $number, in set '
          '${Intake.formatSet(set)}, Year $year, Semester $semester. '
          'Fees, coursework, attendance, discipline and placements start '
          'fresh; their UHPAB attempts carry over. The old number '
          '${student.studentNumber} is closed and still leads to the new one. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Re-enter student'),
          ),
        ],
      ),
    );
