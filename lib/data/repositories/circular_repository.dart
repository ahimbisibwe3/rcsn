import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/errors/app_failure.dart';
import '../models/circular.dart';
import '../models/circular_class.dart';
import '../models/circular_dates.dart';
import '../models/circular_publish_check.dart';
import '../services/connectivity_guard.dart';
import 'fee_repository.dart';

part 'circular_copy.dart';
part 'circular_publish.dart';
part 'circular_support.dart';

/// The semester circular: wording and payment details and class blocks (the
/// senior Bursar), reporting dates (the Registrar). Methods a test fake
/// overrides stay in this class; the long ones hand over to the parts.
class CircularRepository {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FeeRepository _fees;

  CircularRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FeeRepository? fees,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _fees = fees ?? FeeRepository();

  DocumentReference<Map<String, dynamic>> _circular(String semester) =>
      _firestore.collection('circulars').doc(semester);

  /// Newest semester first.
  Stream<List<Circular>> watchAll() =>
      _firestore.collection('circulars').snapshots().map(
            (snap) => snap.docs.map(_parse).toList()
              ..sort((a, b) => b.semester.compareTo(a.semester)),
          );

  /// Null if there is no circular for [semester].
  Stream<Circular?> watchCircular(String semester) => _circular(semester)
      .snapshots()
      .map((doc) => doc.exists ? _parse(doc) : null);

  Stream<List<CircularClass>> watchClasses(String semester) =>
      _circular(semester).collection('classes').snapshots().map(_classes);

  /// Reporting dates by class key.
  Stream<Map<String, CircularDates>> watchDates(String semester) =>
      _circular(semester).collection('dates').snapshots().map(
            (snap) => {
              for (final d in snap.docs) d.id: CircularDates.fromMap(d.data()),
            },
          );

  /// Creates or updates a draft. A published circular is never rewritten.
  Future<void> saveDraft(Circular circular) {
    _check(circular.problems);
    if (!circular.isDraft) {
      throw const CircularFailure('A published circular cannot be changed.');
    }
    return _run(
      () => _circular(circular.semester).set({...circular.toMap(), ..._stamp()}),
    );
  }

  Future<void> saveClass(String semester, CircularClass block) {
    _check(block.problems);
    return _run(
      () => _circular(semester)
          .collection('classes')
          .doc(block.classKey)
          .set({...block.toMap(), ..._stamp()}),
    );
  }

  Future<void> deleteClass(String semester, String classKey) => _run(
        () => _circular(semester).collection('classes').doc(classKey).delete(),
      );

  /// The Registrar's dates; allowed after publishing, because dates move.
  Future<void> saveDates(
    String semester,
    String classKey,
    CircularDates dates,
  ) {
    _check(dates.problems);
    return _run(
      () => _circular(semester)
          .collection('dates')
          .doc(classKey)
          .set({...dates.toMap(), ..._stamp()}),
    );
  }

  /// Copies the wording and the chosen class blocks (all when [classKeys] is
  /// null) into a new draft. Dates are not copied: they change every semester.
  Future<void> copyFromSemester(
    String from,
    String to, {
    String? title,
    Set<String>? classKeys,
  }) =>
      _copyFromSemester(from, to, title: title, classKeys: classKeys);

  /// Fills the block for [toKey] from the one for [fromKey]; edit the rest.
  Future<void> copyClass(String semester, String fromKey, String toKey) =>
      _copyClass(semester, fromKey, toKey);

  /// Applies each class total to the students' tuition, then locks the draft.
  Future<void> publish(String semester) => _publish(semester);
}
