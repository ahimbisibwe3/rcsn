import 'package:material_ui/material_ui.dart';
import '../../core/constants/academic_structure.dart';

/// Shared Program, Year, Semester picker; offers only valid semesters.
class AcademicStructurePicker extends StatefulWidget {
  final ProgramType? initialTrack;
  final int? initialYear;
  final int? initialSemester;
  final void Function(ProgramType? track, int? year, int? semester) onChanged;

  const AcademicStructurePicker({
    super.key,
    this.initialTrack,
    this.initialYear,
    this.initialSemester,
    required this.onChanged,
  });

  @override
  State<AcademicStructurePicker> createState() =>
      _AcademicStructurePickerState();
}

class _AcademicStructurePickerState extends State<AcademicStructurePicker> {
  ProgramType? _track;
  int? _year;
  int? _semester;

  @override
  void initState() {
    super.initState();
    _track = widget.initialTrack;
    _year = widget.initialYear;
    _semester = widget.initialSemester;
  }

  List<int> get _availableYears {
    final track = _track;
    if (track == null) return [];
    return kTrackDefinitions[track]!.semestersPerYear.keys.toList()..sort();
  }

  List<int> get _availableSemesters {
    final track = _track;
    final year = _year;
    if (track == null || year == null) return [];
    final count = kTrackDefinitions[track]!.semestersPerYear[year];
    if (count == null) return [];
    return List.generate(count, (i) => i + 1);
  }

  void _onTrackChanged(ProgramType? track) {
    setState(() {
      _track = track;
      // New track: reset year and semester.
      _year = null;
      _semester = null;
    });
    widget.onChanged(_track, _year, _semester);
  }

  void _onYearChanged(int? year) {
    setState(() {
      _year = year;
      _semester = null;
    });
    widget.onChanged(_track, _year, _semester);
  }

  void _onSemesterChanged(int? semester) {
    setState(() => _semester = semester);
    widget.onChanged(_track, _year, _semester);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<ProgramType>(
          initialValue: _track,
          decoration: const InputDecoration(labelText: 'Program / Track'),
          items: kAllTracks
              .map((t) => DropdownMenuItem(
                    value: t.type,
                    child: Text(t.label),
                  ))
              .toList(),
          onChanged: _onTrackChanged,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _year,
          decoration: const InputDecoration(labelText: 'Year'),
          // Disabled until a track is picked.
          items: _availableYears
              .map((y) => DropdownMenuItem(value: y, child: Text('Year $y')))
              .toList(),
          onChanged: _availableYears.isEmpty ? null : _onYearChanged,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _semester,
          decoration: const InputDecoration(labelText: 'Semester'),
          // Half years show one semester.
          items: _availableSemesters
              .map((s) =>
                  DropdownMenuItem(value: s, child: Text('Semester $s')))
              .toList(),
          onChanged: _availableSemesters.isEmpty ? null : _onSemesterChanged,
        ),
      ],
    );
  }
}
