import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result_pdf.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/admission.dart';
import '../../../data/models/admission_copy.dart';
import '../../../data/services/admission_api.dart';
import '../../../data/services/notification_service.dart';
import 'admission_form_data.dart';
import 'applicant_progress.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/app_text_field.dart';
import 'apply_screen.dart' show admissionReferenceKey;

/// An applicant looks up their application with its reference and phone
/// number, sends the payment again if it was not accepted, and downloads the
/// receipt once it is confirmed.
class ApplicationStatusScreen extends StatefulWidget {
  const ApplicationStatusScreen({super.key});

  @override
  State<ApplicationStatusScreen> createState() =>
      _ApplicationStatusScreenState();
}

class _ApplicationStatusScreenState extends State<ApplicationStatusScreen> {
  final _api = AdmissionApi();
  final _reference = TextEditingController();
  final _phone = TextEditingController();
  final _payer = TextEditingController();
  final _transaction = TextEditingController();

  ApplicationState? _state;
  AppFailure? _error;
  String _method = 'mtn';
  bool _busy = false;
  PickedDocument? _proof;
  bool _notifyOn = false;

  @override
  void initState() {
    super.initState();
    _fillReference();
  }

  Future<void> _fillReference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(admissionReferenceKey);
      if (saved != null && mounted && _reference.text.isEmpty) {
        _reference.text = saved;
      }
    } catch (_) {
      // The applicant types it instead.
    }
  }

  @override
  void dispose() {
    _api.close();
    _reference.dispose();
    _phone.dispose();
    _payer.dispose();
    _transaction.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AdmissionFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() => _run(() async {
        setState(() => _state = null);
        final state = await _api.status(
            _reference.text.trim(), _phone.text.trim());
        if (mounted) setState(() => _state = state);
      });

  Future<void> _pickProof() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || !mounted) return;
    final big = bytes.isEmpty || bytes.length > 3 * 1024 * 1024;
    setState(() {
      _error = big
          ? UnknownFailure('${file.name} is empty or larger than 3 MB.')
          : null;
      if (!big) _proof = (name: file.name, bytes: bytes);
    });
  }

  Future<void> _sendPayment() async {
    if (!isValidPhone(_payer.text) ||
        !isValidTransactionId(_transaction.text)) {
      setState(() => _error = const UnknownFailure(
            'Check the number you paid from and the transaction ID.',
          ));
      return;
    }
    final proof = _proof;
    if (proof == null) {
      setState(() => _error = const UnknownFailure(
            'Attach a screenshot of your payment message.',
          ));
      return;
    }
    await _run(() async {
      // The screenshot first: the payment details are refused without it.
      await _api.resendPaymentProof(
        _reference.text.trim(),
        _phone.text.trim(),
        proof.name,
        proof.bytes,
      );
      await _api.sendPayment(
        _reference.text.trim(),
        _phone.text.trim(),
        PaymentClaim.mobile(
            _method, _payer.text.trim(), _transaction.text.trim()),
      );
      final state =
          await _api.status(_reference.text.trim(), _phone.text.trim());
      if (mounted) {
        setState(() {
          _state = state;
          _proof = null;
        });
      }
    });
  }

  /// Asks this phone to be told when the application changes. Best effort.
  Future<void> _notifyMe() => _run(() async {
        try {
          final service = NotificationService();
          if (!NotificationService.isSupported ||
              !await service.requestPermission()) {
            throw const AdmissionFailure(
              'Allow notifications for this app in your phone settings.',
              0,
            );
          }
          final token = await service.getToken();
          if (token == null) {
            throw const AdmissionFailure(
              'This phone cannot receive notifications right now.',
              0,
            );
          }
          await _api.registerDevice(
              _reference.text.trim(), _phone.text.trim(), token);
          if (mounted) setState(() => _notifyOn = true);
        } on AdmissionFailure {
          rethrow;
        } catch (_) {
          throw const AdmissionFailure(
            'Could not turn notifications on. Try again.',
            0,
          );
        }
      });

  void _downloadReceipt(AdmissionReceipt r) {
    final at = r.confirmedAt?.toLocal();
    saveToPhone(
      context,
      'Receipt ${r.reference}.pdf',
      buildAdmissionPdf(
        title: 'Application fee receipt',
        rows: [
          ('Reference number', r.reference),
          ('Received from', r.fullName),
          ('Amount', 'UGX ${r.amount}'),
          ('Method', methodLabel(r.method)),
          if (r.transactionId.isNotEmpty) ('Transaction ID', r.transactionId),
          if (at != null) ('Confirmed on', isoDate(at)),
        ],
      ),
    );
  }

  Uint8List? _applicationPdf(ApplicationState state, {Uint8List? photo}) {
    final c = state.copy;
    if (c == null) return null;
    return buildAdmissionPdf(
      title: 'Application for admission',
      photo: photo,
      rows: applicationPdfRows(
        reference: _reference.text.trim().toUpperCase(),
        intake: state.intake,
        programmes: state.programmes,
        fullName: c.text('fullName'),
        gender: c.text('gender'),
        dateOfBirth: c.text('dateOfBirth'),
        phone: c.text('phone'),
        email: c.text('email'),
        sponsorName: c.text('sponsorName'),
        sponsorPhone: c.text('sponsorPhone'),
        previousSchool: c.text('previousSchool'),
        indexNumber: c.text('indexNumber'),
        grades: c.grades,
        documents: c.documents,
        method: c.text('method'),
        transactionId: c.text('transactionId'),
        note: state.receipt == null
            ? notAReceipt
            : 'The application fee has been confirmed. See your receipt.',
      ),
    );
  }

  /// The copy with the applicant's own photo; without it if it cannot be
  /// fetched, so a weak connection never blocks the download.
  Future<Uint8List?> _pdfWithPhoto(ApplicationState state) async {
    Uint8List? photo;
    try {
      photo = await _api.myPhoto(_reference.text.trim(), _phone.text.trim());
    } on AppFailure {
      photo = null;
    }
    return _applicationPdf(state, photo: photo);
  }

  List<Widget> _copyButtons(ApplicationState state) {
    if (state.copy == null) return const [];
    final name = 'Application ${_reference.text.trim().toUpperCase()}.pdf';
    return [
      OutlinedButton.icon(
        onPressed: () async {
          final pdf = await _pdfWithPhoto(state);
          if (pdf != null && mounted) await saveToPhone(context, name, pdf);
        },
        icon: const Icon(Icons.download),
        label: const Text('Download application (PDF)'),
      ),
      OutlinedButton.icon(
        onPressed: () async {
          final pdf = await _pdfWithPhoto(state);
          if (pdf != null && mounted) await openToPrint(context, name, pdf);
        },
        icon: const Icon(Icons.print),
        label: const Text('Open to print'),
      ),
    ];
  }

  /// What the school has decided, in the applicant's words.
  List<Widget> _decision(ApplicationState state) {
    final heading = Theme.of(context).textTheme.titleMedium;
    return switch (state.stage) {
      'contacted' => [
          const SizedBox(height: 12),
          const Text('The school has contacted you about your application.'),
        ],
      'rejected' => [
          const SizedBox(height: 12),
          Text('Your application was not accepted.', style: heading),
          if (state.reason.isNotEmpty) Text('Reason: ${state.reason}'),
        ],
      'admitted' => [
          const SizedBox(height: 12),
          Text('You have been admitted.', style: heading),
          SelectableText('Your student number: ${state.admittedNumber}'),
          const SizedBox(height: 4),
          const Text(
            'To create your student account, choose Student on the first '
            'screen, sign in, and enter this number with your full names '
            'and date of birth as on your application.',
          ),
          OutlinedButton.icon(
            onPressed: () => context.go(AppRoutes.welcome),
            icon: const Icon(Icons.login),
            label: const Text('Create your student account'),
          ),
        ],
      _ => const <Widget>[],
    };
  }

  List<Widget> _result(ApplicationState state) => [
        const Divider(height: 32),
        Text(state.paymentLabel,
            style: Theme.of(context).textTheme.titleMedium),
        if (state.paymentReason.isNotEmpty) Text(state.paymentReason),
        ..._decision(state),
        ApplicantProgress(
          state: state,
          notifyOn: _notifyOn,
          onNotify: _busy ? null : _notifyMe,
        ),
        const SizedBox(height: 8),
        Text(intakeTitle(state.intake)),
        for (var i = 0; i < state.programmes.length; i++)
          Text('${i + 1}. ${programmeLabel(state.programmes[i])}'),
        const SizedBox(height: 16),
        ..._copyButtons(state),
        if (state.receipt != null)
          ElevatedButton.icon(
            onPressed: () => _downloadReceipt(state.receipt!),
            icon: const Icon(Icons.download),
            label: const Text('Download receipt (PDF)'),
          )
        else ...[
          const Text('Paid by mobile money? Send or correct the details.'),
          Wrap(
            spacing: 8,
            children: [
              for (final method in const ['mtn', 'airtel'])
                ChoiceChip(
                  label: Text(methodLabel(method)),
                  selected: _method == method,
                  onSelected: (_) => setState(() => _method = method),
                ),
            ],
          ),
          AppTextField(
            controller: _payer,
            label: 'Number you paid from',
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 12),
          AppTextField(controller: _transaction, label: 'Transaction ID'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickProof,
            icon: const Icon(Icons.add_photo_alternate),
            label: Text(_proof == null
                ? 'Attach payment screenshot'
                : 'Screenshot: ${_proof!.name}'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : _sendPayment,
            child: const Text('Send payment details'),
          ),
        ],
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Application status')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AppTextField(
                controller: _reference,
                label: 'Reference number (RCSN-...)',
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _phone,
                label: 'Phone number on the application',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _busy ? null : _check,
                child: const Text('Check'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) AppInlineError(failure: _error!),
              if (_state != null) ..._result(_state!),
            ],
          ),
        ),
      );
}
