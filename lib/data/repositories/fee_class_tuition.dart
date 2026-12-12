part of 'fee_repository.dart';

extension FeeClassTuition on FeeRepository {
  DocumentReference<Map<String, dynamic>> _classTuition(
    ProgramType programType,
    int year,
    int semester,
  ) =>
      _firestore
          .collection('class_tuition')
          .doc('${programType.name}_Y${year}S$semester');

  /// The tuition saved for a class, or null if none has been.
  Future<int?> savedClassTuition(
    ProgramType programType,
    int year,
    int semester,
  ) async {
    try {
      final saved = await _classTuition(programType, year, semester).get();
      return saved.data()?['tuition'] as int?;
    } on FirebaseException {
      throw const FeeFailure(
        'Could not load the saved tuition. Check your connection and try '
        'again.',
      );
    }
  }

  /// Class tuition; students change only via [setClassTuition].
  Future<void> saveClassTuition(
    ProgramType programType,
    int year,
    int semester,
    int tuition,
  ) =>
      _run(
        () => _classTuition(programType, year, semester).set({
          'programType': programType.name,
          'year': year,
          'semester': semester,
          'tuition': tuition,
          ..._stamp(),
        }),
      );

  /// Sets the same tuition on all of [records]. Payments are not touched.
  Future<void> setClassTuition(List<StudentFee> records, int tuition) =>
      _run(() async {
        // A Firestore batch holds at most 500 writes.
        for (var start = 0; start < records.length; start += 400) {
          final batch = _firestore.batch();
          for (final record in records.skip(start).take(400)) {
            batch.update(
              _fees.doc(record.id),
              {'tuition': tuition, ..._stamp()},
            );
          }
          await batch.commit();
        }
      });
}
