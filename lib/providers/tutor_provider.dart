import 'dart:async';

import 'package:flutter/foundation.dart';
import '../data/repositories/tutor_repository.dart';
import '../data/models/tutor_account.dart';
import '../data/models/tutor_assignment.dart';
import '../data/models/subject.dart';
import '../core/errors/app_failure.dart';
import '../data/services/access_cleanup.dart';

/// Tutor's own actions and Registrar actions; rules enforce who.
class TutorProvider extends ChangeNotifier {
  final TutorRepository _repository;

  TutorProvider({TutorRepository? repository})
      : _repository = repository ?? TutorRepository();

  AppFailure? _lastError;
  bool _isProcessing = false;

  AppFailure? get lastError => _lastError;
  bool get isProcessing => _isProcessing;

  // --- Tutor ---

  /// Own assignments; empty = "Not yet assigned".
  Stream<List<TutorAssignment>> watchOwnAssignments(String tutorId) {
    return _repository.watchAssignmentsForTutor(tutorId);
  }

  Future<List<Subject>> getOwnAssignedSubjects(String tutorId) {
    return _repository.getAssignedSubjects(tutorId);
  }

  /// Self-termination.
  Future<void> selfTerminate(String tutorId) async {
    _isProcessing = true;
    _lastError = null;
    notifyListeners();
    try {
      await _repository.selfTerminate(tutorId);
    } on AppFailure catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  // --- Management ---

  Stream<List<TutorAccount>> watchAllTutors() => _repository.watchAllTutors();

  /// Registrar assigns another tutor.
  Future<void> assignTutorToSubject({
    required String tutorId,
    required String subjectId,
    List<String> topics = const [],
  }) async {
    _isProcessing = true;
    _lastError = null;
    notifyListeners();
    try {
      await _repository.assignTutorToSubject(
        tutorId: tutorId,
        subjectId: subjectId,
        topics: topics,
      );
    } on AppFailure catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Future<void> removeAssignment(String assignmentId) async {
    _isProcessing = true;
    notifyListeners();
    try {
      await _repository.removeAssignment(assignmentId);
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  /// Approve a pending tutor (Principal level).
  Future<void> approveTutor(String tutorId) =>
      updateTutorStatus(tutorId: tutorId, status: AccountStatus.active);

  /// Reject a pending tutor: the record is removed.
  Future<void> rejectTutor(String tutorId) async {
    _isProcessing = true;
    _lastError = null;
    notifyListeners();
    try {
      await _repository.rejectTutor(tutorId);
    } on AppFailure catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  /// Change another tutor's status.
  Future<void> updateTutorStatus({
    required String tutorId,
    required AccountStatus status,
  }) async {
    _isProcessing = true;
    _lastError = null;
    notifyListeners();
    try {
      await _repository.updateTutorStatus(tutorId: tutorId, status: status);
      // A suspended tutor loses their access code and devices.
      if (status != AccountStatus.active) unawaited(AccessCleanup.cancel(tutorId));
    } on AppFailure catch (e) {
      _lastError = e;
      rethrow;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }
}
