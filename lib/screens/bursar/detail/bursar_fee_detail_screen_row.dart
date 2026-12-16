part of 'bursar_fee_detail_screen.dart';

extension _BursarFeeDetailScreenStateRow on _BursarFeeDetailScreenState {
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
