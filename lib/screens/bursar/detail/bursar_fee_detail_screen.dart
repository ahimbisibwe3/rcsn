import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/academic_structure.dart';
import '../../../core/constants/user_role.dart';
import '../../../providers/auth_provider.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/fee_export.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/save_file.dart';
import '../../../core/utils/student_number.dart';
import '../../../data/models/student_fee.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../fee_status_label.dart';
import 'payment_dialog.dart';
import 'tuition_dialog.dart';
import 'student_number_dialog.dart';
import 'guardian_names.dart';

part 'bursar_fee_detail_actions.dart';

/// One semester's fees and payments.
class BursarFeeDetailScreen extends StatefulWidget {
  final String feeId;
  /// The Principal sees the record but changes nothing.
  final bool readOnly;

  const BursarFeeDetailScreen({
    super.key,
    required this.feeId,
    this.readOnly = false,
  });

  @override
  State<BursarFeeDetailScreen> createState() => _BursarFeeDetailScreenState();
}

class _BursarFeeDetailScreenState extends State<BursarFeeDetailScreen> {
  final _repository = FeeRepository();
  late final _fee = _repository.watch(widget.feeId).asBroadcastStream();
  late final _payments = _repository.watchPayments(widget.feeId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fee record'),
        actions: [
          // The Bursar side sees a student's personal info (view only).
          StreamBuilder(
            stream: _fee,
            builder: (context, snapshot) {
              final fee = snapshot.data;
              if (fee == null) return const SizedBox.shrink();
              final hasStudentNumber = fee.studentNumber.isNotEmpty;
              return IconButton(
                icon: const Icon(Icons.badge_outlined),
                tooltip: 'Personal info',
                onPressed: () => context.push(
                  AppRoutes.registrarStudentBio,
                  extra: (
                    bioKey: hasStudentNumber
                        ? StudentNumber.bioKey(fee.studentNumber)
                        : fee.paymentNumber,
                    label: hasStudentNumber
                        ? fee.studentNumber
                        : 'Payment code ${fee.paymentNumber}',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<StudentFee?>(
        stream: _fee,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorDisplay(
              failure: UnknownFailure(snapshot.error.toString()),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingIndicator();
          }
          final fee = snapshot.data;
          if (fee == null) {
            return const AppEmptyState(
              icon: Icons.payments,
              title: 'Record not found',
              message: 'Go back and choose a student.',
            );
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(fee.name, style: Theme.of(context).textTheme.headlineSmall),
              Text(fee.studentNumber.isEmpty ? 'No student number yet' : fee.studentNumber),
              Text('Payment code: ${fee.paymentNumber}'),
              if (fee.studentNumber.isEmpty && !widget.readOnly)
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => StudentNumberDialog(
                      repository: _repository,
                      paymentNumber: fee.paymentNumber,
                    ),
                  ),
                  child: const Text('Add student number'),
                ),
              Text(kTrackDefinitions[fee.programType]?.label ??
                  fee.programType.name),
              Text('Year ${fee.year} · Semester ${fee.semester}'),
              GuardianNames(
                repository: _repository,
                paymentNumber: fee.paymentNumber,
                readOnly: widget.readOnly,
              ),
              const SizedBox(height: 16),
              _row('Tuition', formatUgx(fee.tuition)),
              _row('Paid', formatUgx(fee.paid)),
              _row(
                fee.balance < 0 ? 'Credit' : 'Balance',
                formatUgx(fee.balance.abs()),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: FeeStatusLabel(fee.status),
              ),
              if (!widget.readOnly) ...[
              FilledButton.icon(
                onPressed: _recordPayment,
                icon: const Icon(Icons.add),
                label: const Text('Record payment'),
              ),
              OutlinedButton(
                onPressed: () => _editTuition(fee),
                child: const Text('Change tuition'),
              ),
              OutlinedButton(
                onPressed: () => context.push(
                  AppRoutes.bursarAdd,
                  extra: fee,
                ),
                child: const Text('Add another semester'),
              ),
              if (fee.status == FeeStatus.cleared)
                OutlinedButton.icon(
                  onPressed: _clearanceSlip,
                  icon: const Icon(Icons.print),
                  label: const Text('Save clearance slip (PDF)'),
                ),
              ],
              const Divider(height: 32),
              Text('Payments', style: Theme.of(context).textTheme.titleMedium),
              _history(),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _history() => StreamBuilder<List<FeePayment>>(
        stream: _payments,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load the payments.');
          }
          final payments = snapshot.data ?? [];
          if (payments.isEmpty) return const Text('No payments recorded.');
          return Column(
            children: [
              for (final p in payments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(formatUgx(p.amount)),
                  subtitle: Text(
                    '${p.method.label} · ${p.reference}'
                    '${p.recordedAt == null ? '' : '\n${DateFormat('d MMM yyyy, HH:mm').format(p.recordedAt!)}'}',
                  ),
                ),
            ],
          );
        },
      );
}
