import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/print_pdf.dart';
import '../../../core/utils/result_pdf.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import 'admission_form_data.dart';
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

  Uint8List _receiptPdf(AdmissionReceipt r) {
    final at = r.confirmedAt?.toLocal();
    return buildAdmissionPdf(
      title: 'Application fee receipt',
      rows: [
        ('Reference number', r.reference),
        ('Received from', r.fullName),
        ('Amount', 'UGX ${r.amount}'),
        ('Method', methodLabel(r.method)),
        if (r.transactionId.isNotEmpty) ('Transaction ID', r.transactionId),
        if (at != null) ('Confirmed on', isoDate(at)),
      ],
    );
  }

  void _downloadReceipt(AdmissionReceipt r) =>
      saveToPhone(context, 'Receipt ${r.reference}.pdf', _receiptPdf(r));

  void _printReceipt(AdmissionReceipt r) =>
      printPdf(context, 'Receipt ${r.reference}', _receiptPdf(r));

  /// The applicant's copy of what they submitted, rebuilt from the school's
  /// record, with their photo if it can be fetched.
  Future<Uint8List> _applicationPdf(ApplicationState state) async {
    final photo =
        await _api.myPhoto(_reference.text.trim(), _phone.text.trim());
    return buildAdmissionPdf(
      title: 'Application for admission',
      rows: admissionPdfRows(
        state.application,
        paymentConfirmed: state.paymentStatus == 'confirmed',
      ),
      photo: photo,
    );
  }

  Future<void> _downloadApplication(ApplicationState state) async {
    await _run(() async {
      final bytes = await _applicationPdf(state);
      if (!mounted) return;
      await saveToPhone(
          context, 'Application ${_reference.text.trim()}.pdf', bytes);
    });
  }

  Future<void> _printApplication(ApplicationState state) async {
    await _run(() async {
      final bytes = await _applicationPdf(state);
      if (!mounted) return;
      await printPdf(context, 'Application ${_reference.text.trim()}', bytes);
    });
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
        const SizedBox(height: 8),
        Text(intakeTitle(state.intake)),
        for (var i = 0; i < state.programmes.length; i++)
          Text('${i + 1}. ${programmeLabel(state.programmes[i])}'),
        const SizedBox(height: 16),
        if (state.application.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _busy ? null : () => _downloadApplication(state),
                icon: const Icon(Icons.download),
                label: const Text('Download application (PDF)'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _printApplication(state),
                icon: const Icon(Icons.print),
                label: const Text('Print application'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        if (state.receipt != null)
          Wrap(
            spacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => _downloadReceipt(state.receipt!),
                icon: const Icon(Icons.download),
                label: const Text('Download receipt (PDF)'),
              ),
              OutlinedButton.icon(
                onPressed: () => _printReceipt(state.receipt!),
                icon: const Icon(Icons.print),
                label: const Text('Print receipt'),
              ),
            ],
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
