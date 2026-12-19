part of 'student_fee.dart';

/// Payments are immutable; fix with a correction (may be negative).
class FeePayment {
  final int amount;
  final PaymentMethod method;
  final String reference;
  final DateTime? recordedAt;

  /// When the student actually paid; chosen by the Bursar. Older records
  /// have none, so the recorded time stands in for it.
  final DateTime? paidAt;

  const FeePayment({
    required this.amount,
    required this.method,
    required this.reference,
    this.recordedAt,
    this.paidAt,
  });

  DateTime? get when => paidAt ?? recordedAt;

  factory FeePayment.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return FeePayment(
      amount: data['amount'] as int,
      method: PaymentMethod.values.byName(data['method'] as String),
      reference: data['reference'] as String,
      // Null for a moment while the server timestamp is pending.
      recordedAt: (data['createdAt'] as Timestamp?)?.toDate(),
      paidAt: (data['paidAt'] as Timestamp?)?.toDate(),
    );
  }
}
