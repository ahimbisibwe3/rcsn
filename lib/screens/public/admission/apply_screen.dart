import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/result_pdf.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/forms/app_text_field.dart';
import '../../../widgets/profile/pick_photo.dart';
import 'admission_draft_store.dart';
import 'admission_form_data.dart';

part 'apply_later_steps.dart';
part 'apply_send.dart';
part 'apply_steps.dart';
part 'apply_later_steps_pick_proof.dart';
part 'apply_later_steps_payment_step.dart';
part 'apply_send_done.dart';
part 'apply_steps_pick_birth_date.dart';

/// Where the last reference number is kept on this device.
const admissionReferenceKey = 'admission_reference';

const _stepNames = ['Programmes', 'Personal', 'Grades and files', 'Payment'];

/// Applying for admission, in four steps. Open without sign-in.
class ApplyScreen extends StatefulWidget {
  const ApplyScreen({super.key});

  @override
  State<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends State<ApplyScreen>
    with WidgetsBindingObserver {
  final _api = AdmissionApi();
  final _form = AdmissionFormData();
  final _scroll = ScrollController();

  List<AdmissionIntake>? _intakes;
  PaymentDetails? _payment;
  AppFailure? _loadError;
  AppFailure? _error;
  int _step = 0;
  bool _sending = false;
  String? _reference;

  /// An earlier, unfinished application was taken back on this phone.
  bool _restored = false;
  bool _draftChecked = false;

  AdmissionDraft? _draft;
  String _draftForm = '';
  final Map<PickedDocument, String> _uploaded = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _keepDraft();
  }

  /// Not after sending, and not before the form has loaded or been used.
  void _keepDraft() {
    if (_reference != null || _intakes == null || !_form.hasContent) return;
    AdmissionDraftStore.save(_form.toDraft(), _step);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keepDraft();
    _api.close();
    _form.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final intakes = await _api.openIntakes();
      final payment = await _api.paymentDetails();
      final saved = _draftChecked ? null : await AdmissionDraftStore.load();
      if (!mounted) return;
      _draftChecked = true;
      setState(() {
        _intakes = intakes;
        _payment = payment;
        if (saved != null) {
          _form.restoreDraft(saved.form);
          // The photo and documents are not kept, and steps 2 and 3 check
          // for them, so start again from the personal details.
          _step = saved.step > 1 ? 1 : saved.step;
          _restored = _form.hasContent;
        }
        if (!intakes.any((i) => i.id == _form.intake)) _form.intake = null;
        if (intakes.length == 1) _form.intake = intakes.first.id;
        // A way of paying the Bursar has since taken away.
        final offered = {for (final to in payment.methods) to.method};
        if (_form.payMethod != 'school' && !offered.contains(_form.payMethod)) {
          _form.payMethod = 'school';
        }
      });
    } on AdmissionFailure catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _goTo(int step) {
    setState(() {
      _step = step;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _keepDraft();
  }

  void _next() {
    final problem = _form.problem(_step);
    if (problem != null) {
      setState(() => _error = UnknownFailure(problem));
    } else if (_step < 3) {
      _goTo(_step + 1);
    } else {
      _send();
    }
  }

  /// Going back moves a step; leaving a started form asks first.
  Future<void> _back() async {
    if (_step > 0) {
      _goTo(_step - 1);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave the application?'),
        content: const Text(
          'What you have typed is kept on this phone for next time. Your '
          'photo and documents are not, so you will add them again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  Widget _restoredNotice() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'We kept what you typed last time. Add your passport photo, '
                'documents and payment screenshot again.',
              ),
              TextButton(
                onPressed: () async {
                  final router = GoRouter.of(context);
                  await AdmissionDraftStore.clear();
                  // A new screen, so nothing from the old form is left.
                  router.pushReplacement(AppRoutes.publicApply);
                },
                child: const Text('Start again'),
              ),
            ],
          ),
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType type = TextInputType.text,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppTextField(
          controller: controller,
          label: label,
          keyboardType: type,
        ),
      );

  Widget _formBody() => ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        children: [
          if (_restored) _restoredNotice(),
          LinearProgressIndicator(value: (_step + 1) / 4),
          const SizedBox(height: 8),
          Text('Step ${_step + 1} of 4: ${_stepNames[_step]}'),
          ...switch (_step) {
            0 => _programmeStep(),
            1 => _personalStep(),
            2 => _gradesStep(),
            _ => _paymentStep(),
          },
          if (_error != null) AppInlineError(failure: _error!),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _sending ? null : _next,
            child: _sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_step == 3 ? 'Submit application' : 'Next'),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final Widget body;
    final started = _intakes?.isNotEmpty == true && _reference == null;
    if (_reference != null) {
      body = _done();
    } else if (_loadError != null) {
      body = AppErrorDisplay(failure: _loadError!, onRetry: _load);
    } else if (_intakes == null) {
      body = const AppLoadingIndicator();
    } else if (_intakes!.isEmpty) {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Applications are closed at the moment.'),
        ),
      );
    } else {
      body = _formBody();
    }
    return PopScope(
      canPop: !started,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_sending) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Apply for admission'),
          actions: [
            if (_reference == null)
              TextButton(
                onPressed: () =>
                    context.push(AppRoutes.publicApplicationStatus),
                child: const Text('My status'),
              ),
          ],
        ),
        body: SafeArea(child: body),
      ),
    );
  }
}
