part of 'fee_repository.dart';

/// Keeps `fee_status`, the amount-free summary the Registrar reads, in step
/// with the fee records. It is written after each fee change, not inside it,
/// so a failure here never blocks a payment; [reconcileStatuses] repairs it.
extension FeeStatusSync on FeeRepository {
  CollectionReference<Map<String, dynamic>> get _statusDocs =>
      _firestore.collection('fee_status');

  /// `Y1S2` for year 1, semester 2.
  static String semesterKey(int year, int semester) => 'Y${year}S$semester';

  /// The payment code in a record id like `PN12345_Y1S2`.
  static String paymentOfFeeId(String feeId) {
    final cut = feeId.lastIndexOf('_Y');
    return cut < 0 ? feeId : feeId.substring(0, cut);
  }

  /// The summary doc id and statuses for each person among [records].
  static Map<String, Map<String, String>> summaries(
    List<StudentFee> records,
  ) {
    final out = <String, Map<String, String>>{};
    for (final fee in records) {
      final key = fee.studentNumber.isNotEmpty
          ? StudentNumber.bioKey(fee.studentNumber)
          : fee.paymentNumber;
      (out[key] ??= {})[semesterKey(fee.year, fee.semester)] = fee.status.name;
    }
    return out;
  }

  /// Rewrites the summary of one payment code. Best effort.
  Future<void> syncStatus(String paymentNumber) async {
    try {
      final records = await _fetch(
        _fees.where('paymentNumber', isEqualTo: paymentNumber),
      );
      final batch = _firestore.batch();
      summaries(records).forEach((key, statuses) {
        batch.set(_statusDocs.doc(key), {'statuses': statuses, ..._stamp()});
      });
      await batch.commit();
    } on AppFailure {
      // The reconcile on the Student fees screen repairs it later.
    } on FirebaseException {
      // Same.
    }
  }

  /// Writes any summary that is missing or differs from [all]. Run when the
  /// Bursar opens the student list.
  Future<void> reconcileStatuses(List<StudentFee> all) async {
    try {
      final want = summaries(all);
      final have = await _statusDocs.get();
      final current = {
        for (final doc in have.docs)
          doc.id: Map<String, String>.from(
            (doc.data()['statuses'] as Map?) ?? const {},
          ),
      };
      final stale = [
        for (final e in want.entries)
          if (!_sameStatuses(current[e.key], e.value)) e.key,
      ];
      for (var i = 0; i < stale.length; i += 20) {
        final batch = _firestore.batch();
        for (final key in stale.skip(i).take(20)) {
          batch.set(_statusDocs.doc(key), {'statuses': want[key], ..._stamp()});
        }
        await batch.commit();
      }
    } on FirebaseException {
      // Best effort; the next visit tries again.
    }
  }

  static bool _sameStatuses(Map<String, String>? a, Map<String, String> b) {
    if (a == null || a.length != b.length) return false;
    for (final e in b.entries) {
      if (a[e.key] != e.value) return false;
    }
    return true;
  }
}
