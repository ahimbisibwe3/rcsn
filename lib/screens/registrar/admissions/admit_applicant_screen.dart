import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/utils/student_number.dart';
import '../../../core/utils/student_number_suggester.dart';
import '../../../data/models/admission.dart';
import '../../../data/models/intake.dart';
import '../../../data/repositories/intake_repository.dart';
import '../../../data/repositories/student_bio_repository.dart';
import '../../../data/repositories/student_number_repository.dart';
import '../../../data/repositories/student_repository.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'admission_letter_form.dart';

/// Registers an applicant as a first-year student: the same record the
/// Registrar makes by hand, with the bio data and photo carried over.
class AdmitApplicantScreen extends StatefulWidget {
  final AdmissionRecord record;
  final Uint8List? photo;

  const AdmitApplicantScreen({super.key, required this.record, this.photo});

  @override
  State<AdmitApplicantScreen> createState() => _AdmitApplicantScreenState();
}

class _AdmitApplicantScreenState extends State<AdmitApplicantScreen> {
  final _api = AdmissionApi();
  final _students = StudentRepository();
  final _number = TextEditingController();
  final _set = TextEditingController();
  final _letter = AdmissionLetterControllers();

  Intake? _intake;
  ProgramType? _track;
  AppFailure? _error;
  bool _busy = true;
  // Set once the student exists, so a retry never registers twice.
  String? _created;
  final List<String> _missed = [];

  @override
  void initState() {
    super.initState();
    for (final track in kAllTracks) {
      if (widget.record.programmes.isNotEmpty &&
          track.type.name == widget.record.programmes.first) {
        _track = track.type;
      }
    }
    _letter.className.text = _trackLabel();
    _letter.semester.text =
        'Semester 1, ${intakeTitle(widget.record.intake)}';
    _load();
  }

  String _trackLabel() {
    for (final track in kAllTracks) {
      if (track.type == _track) return track.label;
    }
    return '';
  }

  /// The Registrar's saved wording, unless a failure: they type it instead.
  Future<void> _loadTemplate() async {
    try {
      final saved = await _api.offerTemplate();
      if (!mounted) return;
      if (_letter.requirements.text.isEmpty) {
        _letter.requirements.text = saved.requirements;
      }
      if (_letter.schoolInfo.text.isEmpty) {
        _letter.schoolInfo.text = saved.schoolInfo;
      }
    } on AppFailure {
      // Left empty.
    }
  }

  @override
  void dispose() {
    _api.close();
    _number.dispose();
    _set.dispose();
    _letter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _intake = await IntakeRepository().get(widget.record.intake);
      await _loadTemplate();
      if (mounted) await _suggest();
    } on AppFailure catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The set and next free number for the intake and programme.
  Future<void> _suggest() async {
    final track = _track;
    final intake = _intake;
    if (track == null || intake == null) return;
    final set = intake.setFor(track);
    _set.text = set == null ? '' : Intake.formatSet(set);
    final prefix =
        StudentNumberSuggester.prefixFor(intake: intake.label, track: track);
    try {
      final existing = await _students.numbersWithPrefix(prefix);
      if (mounted && track == _track) {
        _number.text = StudentNumberSuggester.suggest(prefix, existing);
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Keeps the wording as the starting point for every later letter.
  Future<void> _saveWording() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.saveOfferTemplate(
        _letter.requirements.text.trim(),
        _letter.schoolInfo.text.trim(),
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved as the starting wording.')),
      );
    } on AppFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _admit() async {
    final intake = _intake;
    final track = _track;
    final number = StudentNumber.normalize(_number.text.trim());
    final setText = _set.text.trim();
    final set = num.tryParse(setText);
    final letter = _letter.read();
    if (_created == null) {
      String? problem;
      if (intake == null || !intake.isAdmitting) {
        problem = 'This intake is not open for admission.';
      } else if (track == null || number.isEmpty) {
        problem = 'Choose the programme and enter the student number.';
      } else if (setText.isNotEmpty &&
          (set == null || set < 1 || set > 999)) {
        problem = 'The set must be a number from 1 to 999.';
      } else if (letter.problem != null) {
        problem = letter.problem;
      }
      if (problem != null) {
        setState(() => _error = UnknownFailure(problem));
        return;
      }
      if (!await _sure(number) || !mounted) return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_created == null) {
        final mismatch = await StudentNumberRepository().check(number);
        if (mismatch != null) throw UnknownFailure(mismatch);
        await _students.createStudentRecord(
          studentNumber: number,
          name: widget.record.fullName,
          programType: track!,
          year: 1,
          semester: 1,
          intake: intake!.id,
          setNumber: set,
        );
        _created = number;
        await _carryOver(number);
      }
      await _api.markAdmitted(widget.record.id, _created!, offer: letter.offer);
      messenger.showSnackBar(SnackBar(
        content: Text(_missed.isEmpty
            ? 'Admitted as $_created.'
            : 'Admitted as $_created. Add the ${_missed.join(' and ')} on the '
                'student\'s record; it was not saved.'),
      ));
      if (mounted) Navigator.of(context).pop(true);
    } on SentForApproval catch (e) {
      // Queued for the Registrar; the application is left as it is.
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) Navigator.of(context).pop(false);
    } on AppFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // The student exists by now, so a failure here is reported, not thrown.
  Future<void> _carryOver(String number) async {
    final bio = StudentBioRepository();
    final key = StudentNumber.bioKey(number);
    try {
      await bio.save(key, {
        for (final field in StudentBioRepository.fields) field: '',
        'dateOfBirth': widget.record.text('dateOfBirth'),
        'secondarySchool': widget.record.text('previousSchool'),
      });
    } on AppFailure {
      _missed.add('bio data');
    }
    if (widget.photo == null) return;
    try {
      await bio.saveOfficialPhoto(key, widget.photo);
    } on AppFailure {
      _missed.add('photo');
    }
  }

  Future<bool> _sure(String number) async {
    final unpaid = widget.record.paymentStatus != 'confirmed';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Admit this applicant?'),
        content: Text(
          '${widget.record.fullName} will be registered as $number.'
          '${unpaid ? '\n\nThe application fee is NOT confirmed.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(unpaid ? 'Admit anyway' : 'Admit'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Admit applicant')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.record.fullName,
                  style: Theme.of(context).textTheme.titleMedium),
              Text('${intakeTitle(widget.record.intake)}, year 1 semester 1'),
              const SizedBox(height: 12),
              DropdownButtonFormField<ProgramType>(
                initialValue: _track,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Programme (in the order they chose)',
                ),
                items: [
                  for (final name in widget.record.programmes)
                    for (final track in kAllTracks)
                      if (track.type.name == name)
                        DropdownMenuItem(
                          value: track.type,
                          child: Text(track.label),
                        ),
                ],
                onChanged: _busy || _created != null
                    ? null
                    : (value) {
                        setState(() => _track = value);
                        _letter.className.text = _trackLabel();
                        _suggest();
                      },
              ),
              const SizedBox(height: 12),
              AppTextField(controller: _number, label: 'Student number'),
              const SizedBox(height: 12),
              AppTextField(
                controller: _set,
                label: 'Set (optional)',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 20),
              AdmissionLetterForm(
                controllers: _letter,
                enabled: !_busy && _created == null,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy ? null : _saveWording,
                  child: const Text(
                    'Use this requirements and school information for every letter',
                  ),
                ),
              ),
              if (_error != null) AppInlineError(failure: _error!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _busy ? null : _admit,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_created == null
                        ? 'Admit'
                        : 'Try again to mark the application'),
              ),
            ],
          ),
        ),
      );
}
