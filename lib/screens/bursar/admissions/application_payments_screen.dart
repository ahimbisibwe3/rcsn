import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/user_role.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data/models/admission.dart';
import '../../../data/services/admission_api.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import 'pay_to_screen.dart';
import 'payment_dialogs.dart';

const _filters = [
  ('awaiting', 'To check'),
  ('unpaid', 'Not paid'),
  ('rejected', 'Rejected'),
  ('confirmed', 'Confirmed'),
];

/// Application fees. The Bursar confirms what reached the school; assistants
/// see the list only (the Worker enforces both).
class ApplicationPaymentsScreen extends StatefulWidget {
  const ApplicationPaymentsScreen({super.key});

  @override
  State<ApplicationPaymentsScreen> createState() =>
      _ApplicationPaymentsScreenState();
}

class _ApplicationPaymentsScreenState extends State<ApplicationPaymentsScreen> {
  final _api = AdmissionApi();
  late Future<List<AdmissionRecord>> _records = _api.payments();
  String _filter = 'awaiting';
  String _query = '';
  bool _busy = false;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _reload() async {
    final next = _api.payments();
    setState(() => _records = next);
    // The builder shows any error.
    await next.then((_) {}, onError: (_) {});
  }

  Future<void> _decide(AdmissionRecord record, String decision) async {
    var reason = '';
    if (decision == 'reject') {
      final given = await askRejectReason(context);
      if (given == null) return;
      reason = given;
    } else if (!await confirmPayment(context, record, decision)) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    var message = decision == 'reject' ? 'Payment rejected.' : 'Payment confirmed.';
    try {
      await _api.decidePayment(record, decision, reason: reason);
    } on AdmissionFailure catch (e) {
      message = e.message;
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (!mounted) return;
    setState(() => _busy = false);
    await _reload();
  }

  Widget _card(AdmissionRecord r, bool isBursar) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.fullName,
                  style: Theme.of(context).textTheme.titleMedium),
              SelectableText(
                '${r.reference}\n'
                '${intakeTitle(r.intake)}\n'
                'Applicant: ${r.text('phone')}\n'
                '${methodLabel(r.method)}'
                '${r.transactionId.isEmpty ? '' : '\nTransaction ID: ${r.transactionId}\nPaid from: ${r.payerPhone}'}',
              ),
              // A refused payment's screenshot is removed, so it shows only
              // while there is something to check or it was confirmed.
              if (r.method != 'school' &&
                  (r.paymentStatus == 'awaiting' ||
                      r.paymentStatus == 'confirmed'))
                TextButton.icon(
                  onPressed: () => showPaymentProof(context, _api, r),
                  icon: const Icon(Icons.image_search),
                  label: const Text('View payment screenshot'),
                ),
              if (isBursar && r.paymentStatus != 'confirmed')
                Wrap(
                  spacing: 8,
                  children: [
                    if (r.paymentStatus == 'awaiting') ...[
                      ElevatedButton(
                        onPressed: _busy ? null : () => _decide(r, 'confirm'),
                        child: const Text('Confirm'),
                      ),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _decide(r, 'reject'),
                        child: const Text('Reject'),
                      ),
                    ],
                    TextButton(
                      onPressed: _busy ? null : () => _decide(r, 'cash'),
                      child: const Text('Paid at the school'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isBursar =
        context.watch<AuthProvider>().resolvedRole == UserRole.bursar;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Application fees'),
        actions: [
          if (isBursar)
            IconButton(
              icon: const Icon(Icons.phone_android),
              tooltip: 'Numbers to pay to',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PayToScreen()),
              ),
            ),
        ],
      ),
      body: FutureBuilder<List<AdmissionRecord>>(
        future: _records,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingIndicator();
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return AppErrorDisplay(
              failure: error is AppFailure
                  ? error
                  : UnknownFailure(error.toString()),
              onRetry: _reload,
            );
          }
          final all = snapshot.data!;
          final shown = [
            for (final r in all)
              if (r.paymentStatus == _filter && r.matches(_query)) r,
          ];
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Name, reference or transaction ID',
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (status, label) in _filters)
                      ChoiceChip(
                        label: Text(
                          '$label (${all.where((r) => r.paymentStatus == status).length})',
                        ),
                        selected: _filter == status,
                        onSelected: (_) => setState(() => _filter = status),
                      ),
                  ],
                ),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nothing here.', textAlign: TextAlign.center),
                  ),
                for (final record in shown) _card(record, isBursar),
              ],
            ),
          );
        },
      ),
    );
  }
}
