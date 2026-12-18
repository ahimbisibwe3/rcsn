part of 'fee_repository.dart';

extension FeeNumbersGuardians on FeeRepository {
  /// The payment number already attached to this student, if any.
  Future<String?> numberFor(String studentNumber) async {
    if (studentNumber.trim().isEmpty) return null;
    final found = await _fees
        .where('studentNumber', isEqualTo: StudentNumber.normalize(studentNumber))
        .limit(1)
        .get();
    return found.docs.isEmpty
        ? null
        : StudentFee.fromFirestore(found.docs.first).paymentNumber;
  }

  DocumentReference<Map<String, dynamic>> _guardians(String paymentNumber) =>
      _firestore.collection('fee_guardians').doc(paymentNumber);

  /// Parent or guardian names, used to check a parent asking for the fees.
  Stream<List<String>> watchGuardians(String paymentNumber) =>
      _guardians(paymentNumber).snapshots().map(
            (doc) => List<String>.from(doc.data()?['names'] as List? ?? []),
          );

  /// Every payment code's parent names, for the shared student search.
  Stream<Map<String, List<String>>> watchAllGuardians() =>
      _firestore.collection('fee_guardians').snapshots().map(
            (snap) => {
              for (final doc in snap.docs)
                doc.id: List<String>.from(doc.data()['names'] as List? ?? []),
            },
          );

  /// One or two names. Blank ones are dropped.
  Future<void> setGuardians(String paymentNumber, List<String> names) async {
    await ConnectivityGuard.requireOnline();
    final kept = [
      for (final name in names)
        if (name.trim().isNotEmpty) name.trim(),
    ];
    final number = StudentFee.normalizeNumber(paymentNumber);
    await FeeRepository._gate.hold(
      PendingType.feeGuardians,
      target: 'fee_guardians/$number',
      summary: 'Guardian names for $number',
      payload: () => {'paymentNumber': number, 'names': kept},
    );
    await _run(
      () => _guardians(number).set({'names': kept, ..._stamp()}),
    );
    await syncStatus(number);
  }

  /// Attaches a new student number to all records under a payment number, once.
  Future<void> attachStudentNumber(String paymentNumber, String studentNumber) async {
    await ConnectivityGuard.requireOnline();
    final normalized = StudentNumber.normalize(studentNumber);
    final existing = await numberFor(normalized);
    // Already attached to this very code: nothing left to do.
    if (existing == paymentNumber) return;
    if (existing != null) {
      throw FeeFailure('That student number already has payment code $existing.');
    }
    await FeeRepository._gate.hold(
      PendingType.feeAttachStudentNumber,
      target: 'fee_numbers/$paymentNumber',
      summary: 'Attach $normalized to payment code $paymentNumber',
      payload: () => {'paymentNumber': paymentNumber, 'studentNumber': normalized},
    );
    await _run(() async {
      final records = await _fees
          .where('paymentNumber', isEqualTo: paymentNumber)
          .get(const GetOptions(source: Source.server));
      final batch = _firestore.batch()
        ..update(_numbers.doc(paymentNumber), {
          'studentNumber': normalized,
          ..._stamp(),
        });
      for (final doc in records.docs) {
        batch.update(doc.reference, {'studentNumber': normalized, ..._stamp()});
      }
      await batch.commit();
    });
    await syncStatus(paymentNumber);
  }
}
