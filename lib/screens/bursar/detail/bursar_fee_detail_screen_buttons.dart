part of 'bursar_fee_detail_screen.dart';

extension _FeeDetailButtons on _BursarFeeDetailScreenState {
  List<Widget> _editButtons(BuildContext context, StudentFee fee) {
    return [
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
    ];
  }
}
