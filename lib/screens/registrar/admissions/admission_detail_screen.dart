import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';
import 'admit_applicant_screen.dart';
import 'interview_section.dart';

/// Everything one applicant sent, with the photo and documents.
class AdmissionDetailScreen extends StatefulWidget {
  final AdmissionRecord record;

  const AdmissionDetailScreen({super.key, required this.record});

  @override
  State<AdmissionDetailScreen> createState() => _AdmissionDetailScreenState();
}

class _AdmissionDetailScreenState extends State<AdmissionDetailScreen> {
  final _api = AdmissionApi();
  List<AdmissionFile> _documents = const [];
  Uint8List? _photo;
  late String _stage = widget.record.stage;
  late String _reason = widget.record.rejectionReason;
  bool _busy = false;

  /// A decision was saved, so the list should reload when this closes.
  bool _changed = false;
  AppFailure? _error;
  bool _loading = true;
  String? _saving;
  late String _interview = widget.record.interviewResult;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final id = widget.record.id;
      final files = await _api.files(id);
      if (!mounted) return;
      setState(() {
        _documents = [
          for (final f in files)
            if (f.file != 'photo') f,
        ];
      });
      if (files.any((f) => f.file == 'photo')) {
        final photo = await _api.fileBytes(id, 'photo');
        if (mounted) setState(() => _photo = photo);
      }
    } on AdmissionFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(AdmissionFile document) async {
    setState(() {
      _saving = document.file;
      _error = null;
    });
    try {
      final bytes = await _api.fileBytes(widget.record.id, document.file);
      if (!mounted) return;
      await saveToPhone(context, document.name, bytes);
    } on AdmissionFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  Future<void> _admit() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            AdmitApplicantScreen(record: widget.record, photo: _photo),
      ),
    );
    // Back to the list, which reloads.
    if (done == true && mounted) Navigator.of(context).pop(true);
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );

  Future<void> _decide(String stage, {String reason = ''}) async {
    setState(() => _busy = true);
    try {
      await _api.decide(widget.record.id, stage, reason: reason);
      if (!mounted) return;
      setState(() {
        _stage = stage;
        _reason = reason;
        _changed = true;
      });
    } on AdmissionFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject this application?'),
        content: TextField(
          controller: controller,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Reason (the applicant will see it)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null) return;
    if (reason.length < 3) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Give a reason of at least 3 letters.')));
      }
      return;
    }
    await _decide('rejected', reason: reason);
  }

  Widget _row(String label, String value) => value.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 130, child: Text(label)),
              Expanded(child: SelectableText(value)),
            ],
          ),
        );

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
      appBar: AppBar(title: Text(r.fullName)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_photo != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Image.memory(_photo!, height: 140),
              ),
            _row('Reference', r.reference),
            _row('Intake', intakeTitle(r.intake)),
            for (var i = 0; i < r.programmes.length; i++)
              _row('Choice ${i + 1}', programmeLabel(r.programmes[i])),
            _row(
              'Application fee',
              switch (r.paymentStatus) {
                'confirmed' => 'Confirmed by the Bursar',
                'awaiting' => 'Waiting for the Bursar',
                'rejected' => 'Not accepted',
                _ => 'Not yet paid',
              },
            ),
            _row('Stage', stageLabel(_stage)),
            _row('Reason', _stage == 'rejected' ? _reason : ''),
            _row('Admitted as', r.admittedNumber),
            InterviewSection(
              record: r,
              api: _api,
              onChanged: (result) => setState(() => _interview = result),
            ),
            if (r.admittedNumber.isEmpty)
              Wrap(
                spacing: 8,
                children: [
                  if (_stage != 'contacted' && _stage != 'rejected')
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _decide('contacted'),
                      icon: const Icon(Icons.phone_callback),
                      label: const Text('Mark contacted'),
                    ),
                  if (_stage != 'rejected')
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _reject,
                      icon: const Icon(Icons.block),
                      label: const Text('Reject'),
                    ),
                  if (_stage != 'new')
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _decide('new'),
                      icon: const Icon(Icons.undo),
                      label: Text(_stage == 'rejected' ? 'Reopen' : 'Back to new'),
                    ),
                ],
              ),
            if (r.admittedNumber.isEmpty && _stage != 'rejected')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ElevatedButton.icon(
                  // The photo goes with the student, so wait for it. Admission
                  // opens once the interview is passed.
                  onPressed:
                      _loading || _interview != 'passed' ? null : _admit,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Admit as student'),
                ),
              ),
            _heading('Applicant'),
            _row('Gender', r.text('gender') == 'female' ? 'Female' : 'Male'),
            _row('Date of birth', r.text('dateOfBirth')),
            _row('Phone', r.text('phone')),
            _row('Email', r.text('email')),
            _row('NIN or birth cert.', r.text('nationalId')),
            _row('Sponsor', r.text('sponsorName')),
            _row('Sponsor phone', r.text('sponsorPhone')),
            _heading('Education'),
            _row('Previous school', r.text('previousSchool')),
            _row('UNEB index', r.text('indexNumber')),
            for (final g in r.grades) _row(g.subject, g.grade),
            _heading('Documents'),
            if (_loading) const LinearProgressIndicator(),
            for (final document in _documents)
              ListTile(
                leading: Icon(document.file == 'payment'
                    ? Icons.receipt_long
                    : Icons.description),
                title: Text(document.file == 'payment'
                    ? 'Payment screenshot: ${document.name}'
                    : document.name),
                trailing: _saving == document.file
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        icon: const Icon(Icons.download),
                        tooltip: 'Save',
                        onPressed:
                            _saving == null ? () => _save(document) : null,
                      ),
              ),
            if (_error != null) ...[
              AppInlineError(failure: _error!),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ],
          ],
        ),
      ),
      ),
    );
  }
}
