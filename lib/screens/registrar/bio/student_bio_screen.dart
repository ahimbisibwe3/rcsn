import 'package:material_ui/material_ui.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/staff_access.dart';
import '../../../data/repositories/student_bio_repository.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/app_text_field.dart';
import '../../../widgets/forms/date_field.dart';
import '../../../core/utils/student_number.dart';
import '../../../data/services/admission_api.dart';
import '../admissions/admission_detail_screen.dart';
import 'official_photo.dart';

/// One student's bio data, opened from the Students screen.
class StudentBioScreen extends StatefulWidget {
  /// bioKey or payment code.
  final String bioKey;

  /// Who this is, for the heading.
  final String label;

  const StudentBioScreen({
    super.key,
    required this.bioKey,
    required this.label,
  });

  @override
  State<StudentBioScreen> createState() => _StudentBioScreenState();
}

class _StudentBioScreenState extends State<StudentBioScreen> {
  static const _labels = {
    'dateOfBirth': 'Date of birth',
    'district': 'Home district',
    'village': 'Village',
    'primarySchool': 'Primary school attended',
    'secondarySchool': 'Secondary school attended',
  };

  final _repository = StudentBioRepository();
  final _formKey = GlobalKey<FormState>();
  final _fields = {
    for (final f in StudentBioRepository.fields) f: TextEditingController(),
  };

  /// Block saving before load, or blanks overwrite.
  bool _loaded = false;
  String? _note;
  AppFailure? _error;
  bool _busy = false;
  bool _findingApplication = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _note = null;
    });
    try {
      await action();
    } on SentForApproval catch (e) {
      // Queued for the Registrar, not an error.
      _note = e.message;
    } on AppFailure catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() => _run(() async {
        final values = await _repository.load(widget.bioKey);
        if (!mounted) return;
        for (final entry in values.entries) {
          _fields[entry.key]!.text = entry.value;
        }
        _loaded = true;
      });

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      await _repository.save(widget.bioKey, {
        for (final entry in _fields.entries) entry.key: entry.value.text,
      });
      _note = 'Saved.';
    });
    if (mounted && _error == null && _note == 'Saved.') {
      Navigator.of(context).maybePop();
    }
  }

  /// The application this student was admitted from, with its photo and
  /// result slips, which stay where the applicant sent them.
  Future<void> _openApplication() async {
    setState(() => _findingApplication = true);
    final api = AdmissionApi();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final all = await api.applications();
      final found = all
          .where((a) =>
              a.admittedNumber.isNotEmpty &&
              StudentNumber.bioKey(a.admittedNumber) == widget.bioKey)
          .toList();
      if (!mounted) return;
      if (found.isEmpty) {
        messenger.showSnackBar(const SnackBar(
          content: Text('This student was not admitted from an application.'),
        ));
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AdmissionDetailScreen(record: found.first),
      ));
    } on AdmissionFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      api.close();
      if (mounted) setState(() => _findingApplication = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The Registrar enters personal info; the Bursar and Principal view it.
    final canEdit = StaffAccess.of(context).canEditStudentBio;
    return Scaffold(
      appBar: AppBar(title: const Text('Student bio data')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (canEdit)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _findingApplication ? null : _openApplication,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Admission application and documents'),
                  ),
                ),
              if (!_loaded && _busy) const LinearProgressIndicator(),
              if (!_loaded && _error != null)
                OutlinedButton(
                  onPressed: _busy ? null : _open,
                  child: const Text('Try again'),
                ),
              if (_loaded && !canEdit)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'View only. The Registrar enters personal info.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (_loaded) ...[
                const SizedBox(height: 16),
                OfficialPhoto(
                  bioKey: widget.bioKey,
                  name: widget.label,
                  canEdit: canEdit,
                ),
                const SizedBox(height: 16),
                AbsorbPointer(
                  absorbing: !canEdit,
                  child: DateField(
                    controller: _fields['dateOfBirth']!,
                    label: _labels['dateOfBirth']!,
                  ),
                ),
                for (final f in StudentBioRepository.fields.skip(1)) ...[
                  const SizedBox(height: 12),
                  AbsorbPointer(
                    absorbing: !canEdit,
                    child: AppTextField(
                    controller: _fields[f]!,
                    label: _labels[f]!,
                    validator: (v) => (v ?? '').length > 100
                        ? 'At most 100 characters'
                        : null,
                  ),
                  ),
                ],
                const SizedBox(height: 16),
                if (canEdit)
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: const Text('Save'),
                  ),
              ],
              if (_error != null) AppInlineError(failure: _error!),
              if (_note != null) Text(_note!),
            ],
          ),
        ),
      ),
    );
  }
}
