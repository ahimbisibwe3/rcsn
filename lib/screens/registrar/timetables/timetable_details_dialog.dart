import 'package:material_ui/material_ui.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../data/models/timetable.dart';

part 'timetable_details_dialog_submit.dart';

/// Title and audience details.
class DetailsDialog extends StatefulWidget {
  final Timetable timetable;

  const DetailsDialog({super.key, required this.timetable});

  @override
  State<DetailsDialog> createState() => _DetailsDialogState();
}

class _DetailsDialogState extends State<DetailsDialog> {
  late final TextEditingController _title;
  late final TextEditingController _subtitle;
  late final TextEditingController _year;
  late TimetableType _type;
  late TimetableAudience _audience;
  late String _programType;
  late int _yearNo;
  late int _semester;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    final t = widget.timetable;
    _title = TextEditingController(text: t.title);
    _subtitle = TextEditingController(text: t.subtitle);
    _year = TextEditingController(text: t.academicYear);
    _type = t.type;
    _audience = t.audience;
    _programType = t.programType;
    _yearNo = t.year;
    _semester = t.semester;
  }

  @override
  void dispose() {
    _title.dispose();
    _subtitle.dispose();
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Timetable details'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Title',
                  errorText: _titleError,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _subtitle,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Subtitle (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _year,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: 'Academic year, e.g. 2026/27',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              _dropdown<TimetableType>(
                label: 'Type',
                values: TimetableType.values,
                selected: _type,
                text: (t) => t.label,
                onSelected: (t) => _type = t,
              ),
              const SizedBox(height: 16),
              _dropdown<TimetableAudience>(
                label: 'Who is it for?',
                values: TimetableAudience.values,
                selected: _audience,
                text: (a) => a.label,
                onSelected: (a) => _audience = a,
              ),
              const SizedBox(height: 16),
              _dropdown<String>(
                label: 'Program',
                values: ['', ...ProgramType.values.map((p) => p.name)],
                selected: _programType,
                text: _programLabel,
                onSelected: (name) {
                  _programType = name;
                  _fixYearAndSemester();
                },
              ),
              const SizedBox(height: 16),
              _dropdown<int>(
                label: 'Year',
                values: _yearChoices,
                selected: _yearNo,
                text: (y) => y == 0 ? 'All years' : 'Year $y',
                onSelected: (y) {
                  _yearNo = y;
                  _fixYearAndSemester();
                },
              ),
              const SizedBox(height: 16),
              _dropdown<int>(
                label: 'Semester',
                values: _semesterChoices,
                selected: _semester,
                text: (s) => s == 0 ? 'All semesters' : 'Semester $s',
                onSelected: (s) => _semester = s,
              ),
              const SizedBox(height: 12),
              const Text(
                'Choose a program to pick subjects by year and semester.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('Done')),
      ],
    );
  }
}
