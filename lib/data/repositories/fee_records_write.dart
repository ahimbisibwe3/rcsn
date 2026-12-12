part of 'fee_repository.dart';

extension FeeRecordsWrite on FeeRepository {
  /// Opens a student's record for a semester, with nothing paid yet.
  Future<String> create({
    required String paymentNumber,
    required String studentNumber,
    required String name,
    required ProgramType programType,
    required int year,
    required int semester,
    required int tuition,
  }) async {
    await ConnectivityGuard.requireOnline();
    final normalized = StudentNumber.normalize(studentNumber);
    final number = StudentFee.normalizeNumber(paymentNumber);
    final ref = _fees.doc(StudentFee.idFor(number, year, semester));
    final numberRef = _numbers.doc(number);
    final existing = await numberFor(normalized);
    if (existing != null && existing != number) {
      throw FeeFailure('This student already has payment number $existing.');
    }
    await FeeRepository._gate.hold(
      PendingType.feeCreate,
      target: 'student_fees/${ref.id}',
      summary: 'Fee record for ${name.trim()}, year $year semester $semester',
      payload: () => {
        'paymentNumber': number,
        'studentNumber': normalized,
        'name': name.trim(),
        'programType': programType.name,
        'year': year,
        'semester': semester,
        'tuition': tuition,
      },
    );
    await _run(() => _firestore.runTransaction((tx) async {
          final owner = await tx.get(numberRef);
          if (owner.exists) {
            final ownerNumber = owner.data()!['studentNumber'] as String;
            if (ownerNumber != normalized) {
              throw FeeFailure(
                ownerNumber.isEmpty
                    ? 'This payment code was opened without a student number. '
                        'Open that student record and use Add student number '
                        'first, then add the new semester.'
                    : normalized.isEmpty
                        ? 'This payment code belongs to student '
                            '$ownerNumber. Enter that student number.'
                        : 'That payment code belongs to another student.',
              );
            }
          }
          // With no student number to compare, the name is what tells students apart.
          if (owner.exists && normalized.isEmpty) {
            final others = await _fees
                .where('paymentNumber', isEqualTo: number)
                .limit(1)
                .get();
            if (others.docs.isNotEmpty &&
                (others.docs.first.data()['name'] as String).toLowerCase() !=
                    name.trim().toLowerCase()) {
              throw const FeeFailure(
                'That payment code belongs to another student.',
              );
            }
          }
          if ((await tx.get(ref)).exists) throw const FeeRecordExists();
          if (!owner.exists) {
            tx.set(numberRef, {'studentNumber': normalized, ..._stamp()});
          }
          tx.set(ref, {
            'paymentNumber': number,
            'studentNumber': normalized,
            'name': name.trim(),
            'programType': programType.name,
            'year': year,
            'semester': semester,
            'tuition': tuition,
            'paid': 0,
            ..._stamp(),
          });
        }));
    return ref.id;
  }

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
