import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_failure.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/forms/app_text_field.dart';

const _networks = ['mtn', 'airtel'];

/// The Bursar sets where applicants send the fee. A network left blank is not
/// offered.
class PayToScreen extends StatefulWidget {
  const PayToScreen({super.key});

  @override
  State<PayToScreen> createState() => _PayToScreenState();
}

class _PayToScreenState extends State<PayToScreen> {
  final _api = AdmissionApi();
  final _numbers = {for (final n in _networks) n: TextEditingController()};
  final _names = {for (final n in _networks) n: TextEditingController()};
  AppFailure? _error;
  bool _busy = true;
  // Saving without having loaded would wipe what is there.
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.close();
    for (final c in [..._numbers.values, ..._names.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final details = await _api.paymentDetails();
      for (final to in details.methods) {
        _numbers[to.method]?.text = to.number;
        _names[to.method]?.text = to.name;
      }
      _loaded = true;
    } on AdmissionFailure catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.savePaymentMethods([
        for (final n in _networks)
          if (_numbers[n]!.text.trim().isNotEmpty)
            (
              method: n,
              number: _numbers[n]!.text.trim(),
              name: _names[n]!.text.trim(),
            ),
      ]);
      messenger.showSnackBar(const SnackBar(content: Text('Saved.')));
    } on AdmissionFailure catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Numbers to pay to')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Applicants see these when they apply. Check each digit.',
              ),
              for (final n in _networks) ...[
                const SizedBox(height: 16),
                Text(methodLabel(n),
                    style: Theme.of(context).textTheme.titleMedium),
                AppTextField(
                  controller: _numbers[n]!,
                  label: 'Phone number or merchant code',
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 8),
                AppTextField(controller: _names[n]!, label: 'Account name'),
              ],
              if (_error != null) AppInlineError(failure: _error!),
              if (!_loaded && !_busy)
                TextButton(onPressed: _load, child: const Text('Try again')),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _busy || !_loaded ? null : _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
}
