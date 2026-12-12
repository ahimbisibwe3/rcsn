import 'package:material_ui/material_ui.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/subject.dart';
import '../../../data/repositories/structure_repository.dart';
import '../../../providers/tutor_provider.dart';
import '../../../widgets/forms/academic_structure_picker.dart';

/// Track picker plus subject dropdown.
class AssignSubjectDialog extends StatefulWidget {
  final String tutorId;
  final TutorProvider tutorProvider;

  const AssignSubjectDialog({super.key, 
    required this.tutorId,
    required this.tutorProvider,
  });

  @override
  State<AssignSubjectDialog> createState() => _AssignSubjectDialogState();
}

class _AssignSubjectDialogState extends State<AssignSubjectDialog> {
  final _structureRepository = StructureRepository();

  ProgramType? _track;
  Subject? _selectedSubject;

  /// Whole subject, or only [_topics].
  bool _wholeSubject = true;
  final Set<String> _topics = {};
  bool _isSubmitting = false;
  AppFailure? _error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Assign to Subject'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AcademicStructurePicker(
              onChanged: (track, year, semester) {
                setState(() {
                  _track = track;
                  _selectedSubject = null; // reset — subjects depend on track
                  _wholeSubject = true;
                  _topics.clear();
                });
              },
            ),
            const SizedBox(height: 12),
            if (_track != null)
              StreamBuilder<List<Subject>>(
                stream: _structureRepository.watchSubjectsForTrack(_track!),
                builder: (context, snapshot) {
                  final subjects = snapshot.data ?? [];
                  if (subjects.isEmpty) {
                    return const Text(
                      'No subjects exist yet for this track — create one '
                      'first under Academic Structure.',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    );
                  }
                  return DropdownButtonFormField<Subject>(
                    initialValue: _selectedSubject,
                    decoration: const InputDecoration(labelText: 'Subject'),
                    items: subjects
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                '${s.name} (Y${s.year} S${s.semester})',
                              ),
                            ))
                        .toList(),
                    onChanged: (s) => setState(() {
                      _selectedSubject = s;
                      _wholeSubject = true;
                      _topics.clear();
                    }),
                  );
                },
              ),
            if (_selectedSubject != null &&
                _selectedSubject!.topics.isNotEmpty) ..._topicsSection(),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!.message, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _isSubmitting ||
                  _selectedSubject == null ||
                  (!_wholeSubject && _topics.isEmpty)
              ? null
              : _assign,
          child: const Text('Assign'),
        ),
      ],
    );
  }

  /// Topics let tutors share a subject.
  List<Widget> _topicsSection() {
    final subject = _selectedSubject!;
    return [
      const SizedBox(height: 12),
      Text('Topics', style: Theme.of(context).textTheme.titleSmall),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Whole subject'),
        subtitle: const Text(
          'Turn off to give this tutor only some topics, so other tutors '
          'can share the subject.',
        ),
        value: _wholeSubject,
        onChanged: (whole) => setState(() {
          _wholeSubject = whole;
          if (whole) _topics.clear();
        }),
      ),
      if (!_wholeSubject)
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in subject.topics)
              FilterChip(
                label: Text(t),
                selected: _topics.contains(t),
                onSelected: (on) => setState(() {
                  if (on) {
                    _topics.add(t);
                  } else {
                    _topics.remove(t);
                  }
                }),
              ),
          ],
        ),
    ];
  }

  Future<void> _assign() async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await widget.tutorProvider.assignTutorToSubject(
        tutorId: widget.tutorId,
        subjectId: _selectedSubject!.id,
        topics: _wholeSubject
            ? const []
            : [
                for (final t in _selectedSubject!.topics)
                  if (_topics.contains(t)) t,
              ],
      );
      if (mounted) Navigator.pop(context);
    } on SentForApproval catch (e) {
      // Queued, not an error: close so it cannot be sent twice.
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } on AppFailure catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
