import 'package:material_ui/material_ui.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../data/models/subject.dart';
import '../../../data/repositories/structure_repository.dart';

/// Common non-subject slots, offered whatever the timetable's program.
const List<String> kCommonSlots = ['Break', 'Lunch', 'Chapel', 'Free period'];

/// Edit one box. When the timetable has a program set, the subjects of that
/// program (narrowed by year and semester, if set) are offered to tap, so the
/// Registrar need not type them.
class CellTextDialog extends StatefulWidget {
  final String boxLabel;
  final String initialText;

  /// ProgramType name, or '' for all programs. 0 = all years / semesters.
  final String programType;
  final int year;
  final int semester;

  const CellTextDialog({
    super.key,
    required this.boxLabel,
    required this.initialText,
    required this.programType,
    required this.year,
    required this.semester,
  });

  @override
  State<CellTextDialog> createState() => _CellTextDialogState();
}

class _CellTextDialogState extends State<CellTextDialog> {
  late final TextEditingController _controller;
  List<Subject> _subjects = const [];
  bool _loading = false;
  bool _failed = false;

  ProgramType? get _program {
    for (final p in ProgramType.values) {
      if (p.name == widget.programType) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    final program = _program;
    if (program == null) return;
    setState(() => _loading = true);
    try {
      final list = await StructureRepository().subjectsFor(
        program,
        year: widget.year,
        semester: widget.semester,
      );
      if (mounted) setState(() => _subjects = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _pick(String name) {
    _controller.text = name;
    _controller.selection = TextSelection.collapsed(offset: name.length);
  }

  String get _scopeLabel {
    final track = kTrackDefinitions[_program]?.label ?? '';
    final y = widget.year == 0 ? '' : ' · Year ${widget.year}';
    final s = widget.semester == 0 ? '' : ' · Semester ${widget.semester}';
    return '$track$y$s';
  }

  Widget _subjectSection() {
    if (_program == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'Set the program, year and semester under Timetable details to '
          'pick subjects here.',
          style: TextStyle(fontSize: 12),
        ),
      );
    }
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_failed) {
      return const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('Could not load subjects. You can still type.',
            style: TextStyle(fontSize: 12)),
      );
    }
    if (_subjects.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text('No subjects are set up for $_scopeLabel yet.',
            style: const TextStyle(fontSize: 12)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text('Subjects: $_scopeLabel',
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in _subjects)
              ActionChip(label: Text(s.name), onPressed: () => _pick(s.name)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Box ${widget.boxLabel}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                autofocus: true,
                minLines: 1,
                maxLines: 6,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Type, or tap a subject below',
                  border: OutlineInputBorder(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text('Common slots',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final slot in kCommonSlots)
                    ActionChip(label: Text(slot), onPressed: () => _pick(slot)),
                ],
              ),
              _subjectSection(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
