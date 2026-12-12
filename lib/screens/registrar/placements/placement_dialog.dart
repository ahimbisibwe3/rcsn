import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/placement.dart';
import '../../../data/repositories/placement_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/date_field.dart';

class PlacementDialog extends StatefulWidget {
  final PlacementRepository repository;
  final String studentNumber;

  /// The placement being changed, or null for a new one.
  final Placement? placement;

  const PlacementDialog({super.key, 
    required this.repository,
    required this.studentNumber,
    required this.placement,
  });

  @override
  State<PlacementDialog> createState() => _PlacementDialogState();
}

class _PlacementDialogState extends State<PlacementDialog> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.placement?.id ?? widget.repository.newId();
  late final _hospital =
      TextEditingController(text: widget.placement?.hospital);
  late final _activities =
      TextEditingController(text: widget.placement?.activities);
  late final _experience =
      TextEditingController(text: widget.placement?.experience);
  late final _start = TextEditingController(text: widget.placement?.startDate);
  late final _end = TextEditingController(text: widget.placement?.endDate);
  bool _busy = false;
  AppFailure? _error;

  @override
  void dispose() {
    for (final c in [_hospital, _activities, _experience, _start, _end]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final dates = Placement.dateError(_start.text, _end.text);
    if (dates != null) {
      setState(() => _error = CourseworkFailure(dates));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.save(
        widget.studentNumber,
        Placement(
          id: _id,
          hospital: _hospital.text.trim(),
          activities: _activities.text.trim(),
          experience: _experience.text.trim(),
          startDate: _start.text,
          endDate: _end.text,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  Widget _text(
    TextEditingController controller,
    String label,
    String missing,
  ) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        textCapitalization: TextCapitalization.sentences,
        maxLength: Placement.maxText,
        minLines: 3,
        maxLines: 8,
        validator: (v) => (v ?? '').trim().isEmpty ? missing : null,
      );

  Widget _dateField(TextEditingController controller, String label) {
    final now = DateTime.now();
    return DateField(
      controller: controller,
      label: label,
      initialDate: now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.placement == null ? 'Add placement' : 'Change placement',
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _hospital,
              decoration: const InputDecoration(labelText: 'Hospital'),
              textCapitalization: TextCapitalization.words,
              maxLength: Placement.maxHospital,
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter the hospital' : null,
            ),
            _dateField(_start, 'Start date'),
            const SizedBox(height: 12),
            _dateField(_end, 'End date'),
            const SizedBox(height: 12),
            _text(
              _activities,
              'Activities to perform',
              'Enter the activities',
            ),
            _text(
              _experience,
              'Experience to gain',
              'Enter the experience to gain',
            ),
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
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
