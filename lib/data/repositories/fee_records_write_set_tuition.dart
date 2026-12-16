part of 'fee_repository.dart';

extension FeeRecordsWriteSetTuition on FeeRepository {
  Future<void> setTuition(String feeId, int tuition) async {

    await ConnectivityGuard.requireOnline();
    await FeeRepository._gate.hold(
      PendingType.feeTuition,
      target: 'student_fees/$feeId',
      summary: 'Change tuition of $feeId',
      payload: () => {'feeId': feeId, 'tuition': tuition},
    );
    await _run(
      () => _fees.doc(feeId).update({'tuition': tuition, ..._stamp()}),
    );
  }

  /// Adds payment and total atomically; a [paymentId] records only once.
  Future<void> recordPayment(
    String feeId,
    FeePayment payment, {
    String? paymentId,
  }) async {
    await ConnectivityGuard.requireOnline();
    await FeeRepository._gate.hold(
      PendingType.feePayment,
      target: 'student_fees/$feeId',
      summary: 'Payment of ${payment.amount} on $feeId',
      payload: () => {
        'feeId': feeId,
        'amount': payment.amount,
        'method': payment.method.name,
        'reference': payment.reference.trim(),
      },
    );
    final feeRef = _fees.doc(feeId);
    final paymentRef = feeRef.collection('payments').doc(paymentId);
    await _run(() => _firestore.runTransaction((tx) async {
          final snapshot = await tx.get(feeRef);
          if (!snapshot.exists) {
            throw const FeeFailure('This fee record no longer exists.');
          }
          if (paymentId != null && (await tx.get(paymentRef)).exists) return;
          final paid = StudentFee.fromFirestore(snapshot).paid + payment.amount;
          if (paid < 0) {
            throw const FeeFailure(
              'A correction cannot take the amount paid below zero.',
            );
          }
          tx.set(paymentRef, {
            'amount': payment.amount,
            'method': payment.method.name,
            'reference': payment.reference.trim(),
            'recordedBy': _uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
          tx.update(feeRef, {
            'paid': paid,
            'lastPaymentId': paymentRef.id,
            ..._stamp(),
          });
        }));
  }
}
