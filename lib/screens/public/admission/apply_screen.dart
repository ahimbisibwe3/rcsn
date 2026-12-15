import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/academic_structure.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/print_pdf.dart';
import '../../../core/utils/result_pdf.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../../../widgets/forms/app_text_field.dart';
import '../../../widgets/profile/pick_photo.dart';
import '../../../data/services/admission_draft_store.dart';
import 'admission_form_data.dart';

part 'apply_later_steps.dart';
part 'apply_send.dart';
part 'apply_steps.dart';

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

  /// A form saved on this phone earlier, offered until the applicant decides.
  SavedAdmissionDraft? _offer;

  AdmissionDraft? _draft;
  String _draftForm = '';
  final Map<PickedDocument, String> _uploaded = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _checkSaved();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Closing the app should not lose what was typed.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _saveDraft();
    }
  }

  Future<void> _checkSaved() async {
    final saved = await AdmissionDraftStore.load();
    if (saved != null && mounted) setState(() => _offer = saved);
  }

  /// Keeps the typed values on this phone. Nothing is kept once submitted, or
  /// while an earlier saved form is still waiting for an answer.
  Future<void> _saveDraft() async {
    if (_reference != null || _offer != null || !_form.isStarted) return;
    try {
      await AdmissionDraftStore.save(_step, _form.toDraft());
    } catch (_) {
      // Not essential.
    }
  }

  void _continueSaved() {
    final saved = _offer!;
    _form.restore(saved.form);
    // The intake may have closed since.
    if (_form.intake != null &&
        _intakes != null &&
        !_intakes!.any((i) => i.id == _form.intake)) {
      _form.intake = null;
    }
    setState(() {
      _step = saved.step;
      _offer = null;
    });
  }

  Future<void> _discardSaved() async {
    await AdmissionDraftStore.clear();
    if (mounted) setState(() => _offer = null);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      if (!mounted) return;
      setState(() {
        _intakes = intakes;
        _payment = payment;
        if (intakes.length == 1) _form.intake = intakes.first.id;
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
    _saveDraft();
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
          'What you have typed is kept on this phone for a week, so you can '
          'continue later. Your photo and documents will need to be added again.',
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
    if (leave == true) {
      await _saveDraft();
      if (mounted) Navigator.of(context).pop();
    }
  }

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

  Widget _savedBanner() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You have an unfinished application',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                'Saved on ${isoDate(_offer!.savedAt.toLocal())}. Your photo, '
                'documents and payment screenshot need to be added again.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  ElevatedButton(
                    onPressed: _continueSaved,
                    child: const Text('Continue'),
                  ),
                  TextButton(
                    onPressed: _discardSaved,
                    child: const Text('Start over'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _formBody() => ListView(
        controller: _scroll,
        padding: const EdgeInsets.all(16),
        children: [
          if (_offer != null) _savedBanner(),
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
