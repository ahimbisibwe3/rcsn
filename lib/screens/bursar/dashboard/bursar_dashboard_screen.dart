import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/fee_export.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/save_file.dart';
import '../../../data/models/student_fee.dart';
import '../../../data/repositories/fee_repository.dart';
import '../../../core/errors/app_failure.dart';
import '../../../widgets/staff/section_drawers.dart';
import '../../../widgets/staff/staff_drawer.dart';
import '../../../widgets/common/app_empty_state.dart';
import '../../../widgets/common/app_error_display.dart';
import '../../../widgets/common/app_loading_indicator.dart';
import '../fee_status_label.dart';

/// Fee list with search, filter and totals; [readOnly] for the Principal.
class BursarDashboardScreen extends StatefulWidget {
  final bool readOnly;

  const BursarDashboardScreen({super.key, this.readOnly = false});

  @override
  State<BursarDashboardScreen> createState() => _BursarDashboardScreenState();
}

class _BursarDashboardScreenState extends State<BursarDashboardScreen> {
  final _records = FeeRepository().watchAll();
  String _search = '';
  FeeStatus? _filter; // null = all

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const DrawerMenuButton(),
        title: const Text('Student fees'),
      ),
      drawer: feesDrawer(context, readOnly: widget.readOnly),
      floatingActionButton: widget.readOnly ? null : FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.bursarAdd),
        icon: const Icon(Icons.note_add),
        label: const Text('Add fee record'),
      ),
      body: StreamBuilder<List<StudentFee>>(
        stream: _records,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return AppErrorDisplay(
              failure: UnknownFailure(snapshot.error.toString()),
            );
          }
          if (!snapshot.hasData) return const AppLoadingIndicator();

          final all = snapshot.data!;
          if (all.isEmpty) {
            return AppEmptyState(
              icon: Icons.payments,
              title: 'No fee records yet',
              message: widget.readOnly
                  ? 'The Bursar has not added any.'
                  : 'Tap "Add fee record" to open the first one.',
            );
          }

          final query = _search.trim().toLowerCase();
          final shown = all
              .where((f) => _filter == null || f.status == _filter)
              .where((f) =>
                  f.name.toLowerCase().contains(query) ||
                  f.studentNumber.toLowerCase().contains(query) ||
                  f.paymentNumber.toLowerCase().contains(query))
              .toList();
          final collected = shown.fold<int>(0, (sum, f) => sum + f.paid);
          // Overpayments by one student do not reduce what others owe.
          final owed = shown.fold<int>(
              0, (sum, f) => sum + (f.balance > 0 ? f.balance : 0));

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search name, student number or payment code',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _search = value),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final status in [null, ...FeeStatus.values])
                      ChoiceChip(
                        label: Text(status?.label ?? 'All'),
                        selected: _filter == status,
                        onSelected: (_) => setState(() => _filter = status),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '${shown.length} records · Paid ${formatUgx(collected)} · '
                  'Owed ${formatUgx(owed)}',
                  textAlign: TextAlign.center,
                ),
              ),
              // Exports what the search and filter show.
              TextButton.icon(
                onPressed: shown.isEmpty
                    ? null
                    : () => saveToPhone(
                          context,
                          'fees-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv',
                          feesCsv(shown),
                        ),
                icon: const Icon(Icons.download),
                label: const Text('Export CSV'),
              ),
              const Divider(),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: shown.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final fee = shown[i];
                    final ids = fee.studentNumber.isEmpty
                        ? fee.paymentNumber
                        : '${fee.paymentNumber} · ${fee.studentNumber}';
                    return ListTile(
                      title: Text(fee.name),
                      subtitle: Text(
                        '$ids\nYear ${fee.year}, Sem ${fee.semester} · '
                        'Balance ${formatUgx(fee.balance)}',
                      ),
                      isThreeLine: true,
                      trailing: FeeStatusLabel(fee.status),
                      onTap: () => context.push(
                        widget.readOnly
                            ? AppRoutes.principalFeeRecord
                            : AppRoutes.bursarRecord,
                        extra: fee.id,
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
