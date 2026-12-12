import 'package:material_ui/material_ui.dart';
import '../../../data/models/uhpab_registration.dart';

/// Ticks the papers UHPAB registered the student for, from a pre-filled list:
/// the papers of the student's class that can still be sat, then the carried
/// retakes. A paper left unticked is missed.
class RegistrationCard extends StatefulWidget {
  /// For example `Year 2, Semester 1`.
  final String classLabel;

  /// The pre-filled list.
  final List<RegisteredPaper> candidates;

  /// What is saved for this class, or null.
  final UhpabRegistration? saved;
  final bool canEdit;
  final bool busy;
  final Future<void> Function(List<RegisteredPaper> papers) onSave;

  const RegistrationCard({
    super.key,
    required this.classLabel,
    required this.candidates,
    required this.saved,
    required this.canEdit,
    required this.busy,
    required this.onSave,
  });

  @override
  State<RegistrationCard> createState() => _RegistrationCardState();
}

class _RegistrationCardState extends State<RegistrationCard> {
  late Set<String> _ticked = _savedIds();
  bool _dirty = false;

  Set<String> _savedIds() =>
      {for (final p in widget.saved?.papers ?? <RegisteredPaper>[]) p.subjectId};

  /// The candidates, plus any saved paper that has since dropped off the list.
  List<RegisteredPaper> get _papers {
    final listed = {for (final p in widget.candidates) p.subjectId};
    return [
      ...widget.candidates,
      for (final p in widget.saved?.papers ?? <RegisteredPaper>[])
        if (!listed.contains(p.subjectId)) p,
    ];
  }

  @override
  void didUpdateWidget(RegistrationCard old) {
    super.didUpdateWidget(old);
    // Follow the saved registration until the Registrar has changed a tick.
    if (!_dirty) _ticked = _savedIds();
  }

  Future<void> _save() async {
    await widget.onSave([
      for (final p in _papers)
        if (_ticked.contains(p.subjectId)) p,
    ]);
    if (mounted) setState(() => _dirty = false);
  }

  @override
  Widget build(BuildContext context) {
    final papers = _papers;
    final editable = widget.canEdit && !widget.busy;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Registration for ${widget.classLabel}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              widget.saved == null
                  ? 'Not registered yet. Tick the papers UHPAB registered.'
                  : 'Saved. A paper left unticked is missed.',
            ),
            if (papers.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No papers to register for.'),
              ),
            for (final p in papers)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(p.subjectName),
                subtitle: Text(
                  'Year ${p.year}, Semester ${p.semester}'
                  '${p.retake ? ' · Retake' : ''}',
                ),
                value: _ticked.contains(p.subjectId),
                onChanged: editable
                    ? (value) => setState(() {
                          _dirty = true;
                          if (value == true) {
                            _ticked.add(p.subjectId);
                          } else {
                            _ticked.remove(p.subjectId);
                          }
                        })
                    : null,
              ),
            if (widget.canEdit && papers.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: editable
                        ? () => setState(() {
                              _dirty = true;
                              _ticked = {for (final p in papers) p.subjectId};
                            })
                        : null,
                    child: const Text('Tick all'),
                  ),
                  OutlinedButton(
                    onPressed: editable && (_dirty || widget.saved == null)
                        ? _save
                        : null,
                    child: const Text('Save registration'),
                  ),
                ],
              ),
            if (!widget.canEdit)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('You can view this but not change it.'),
              ),
          ],
        ),
      ),
    );
  }
}
