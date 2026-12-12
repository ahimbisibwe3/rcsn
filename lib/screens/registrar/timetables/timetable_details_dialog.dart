import 'package:material_ui/material_ui.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../data/models/timetable.dart';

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

  void _submit() {
    final title = _title.text.trim();
    if (title.length < 3) {
      setState(() => _titleError = 'Enter a title (at least 3 characters)');
      return;
    }
    Navigator.of(context).pop(
      widget.timetable.copyWith(
        title: title,
        subtitle: _subtitle.text.trim(),
        academicYear: _year.text.trim(),
        type: _type,
        audience: _audience,
        programType: _programType,
        year: _yearNo,
        semester: _semester,
      ),
    );
  }

  /// A drop-down; rebuilt when its value changes from elsewhere (resets).
  Widget _dropdown<T>({
    required String label,
    required List<T> values,
    required T selected,
    required String Function(T) text,
    required void Function(T) onSelected,
  }) {
    return DropdownButtonFormField<T>(
      key: ValueKey('$label|$selected|${values.length}'),
      initialValue: values.contains(selected) ? selected : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final v in values)
          DropdownMenuItem<T>(value: v, child: Text(text(v))),
      ],
      onChanged: (v) {
        if (v != null) setState(() => onSelected(v));
      },
    );
  }

  String _programLabel(String name) {
    if (name.isEmpty) return 'All programs';
    for (final p in ProgramType.values) {
      if (p.name == name) return kTrackDefinitions[p]?.label ?? name;
    }
    return name;
  }

  ProgramType? get _track {
    for (final p in ProgramType.values) {
      if (p.name == _programType) return p;
    }
    return null;
  }

  /// Years the chosen program has; all four options when no program is set.
  List<int> get _yearChoices {
    final def = kTrackDefinitions[_track];
    if (def == null) return const [0, 1, 2, 3];
    return [0, ...(def.semestersPerYear.keys.toList()..sort())];
  }

  /// Semesters the chosen program has in the chosen year.
  List<int> get _semesterChoices {
    final def = kTrackDefinitions[_track];
    final count = def?.semestersPerYear[_yearNo];
    if (def == null || count == null) return const [0, 1, 2];
    return [0, for (var s = 1; s <= count; s++) s];
  }

  /// After the program or year changes, drop a year or semester it lacks.
  void _fixYearAndSemester() {
    if (!_yearChoices.contains(_yearNo)) _yearNo = 0;
    if (!_semesterChoices.contains(_semester)) _semester = 0;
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
                'With a program chosen, tapping a box in the timetable '
                'offers that program\'s subjects for the year and semester.',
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
