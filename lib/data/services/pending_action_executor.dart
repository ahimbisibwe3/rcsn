import 'academic_request_executor.dart';
import 'dart:async';
import 'student_request_executor.dart';

import 'deputy_request_executor.dart';
import '../../core/constants/academic_structure.dart';
import '../../core/errors/app_failure.dart';
import '../models/attendance.dart';
import '../models/coursework.dart';
import '../models/discipline_case.dart';
import '../models/intake.dart';
import '../models/pending_action.dart';
import '../models/placement.dart';
import '../models/trash_item.dart';
import '../models/tutor_account.dart';
import '../models/student_fee.dart';
import '../models/uhpab.dart';
import '../models/uhpab_attempt.dart';
import '../models/uhpab_registration.dart';
import '../repositories/account_exit_repository.dart';
import '../repositories/attendance_repository.dart';
import '../repositories/coursework_repository.dart';
import '../repositories/discipline_repository.dart';
import '../repositories/fee_repository.dart';
import '../repositories/intake_repository.dart';
import '../repositories/placement_repository.dart';
import '../repositories/student_number_repository.dart';
import '../repositories/student_reentry_repository.dart';
import '../repositories/student_repository.dart';
import '../repositories/trash_repository.dart';
import '../repositories/tutor_repository.dart';
import 'access_cleanup.dart';
import '../repositories/uhpab_attempt_repository.dart';
import '../repositories/uhpab_repository.dart';

/// Runs an approved proposal via the same repository method.
class PendingActionExecutor {
  Future<void> apply(PendingAction action) async {
    if (!action.canApprove) {
      throw const UnknownFailure(
        'This request cannot be approved here. Reject it, or update the app.',
      );
    }
    try {
      await _apply(action.type!, action.payload, action.id);
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const UnknownFailure(
        'This request could not be carried out. Reject it and ask for it to '
        'be sent again.',
      );
    }
  }

  Future<void> _apply(
    PendingType type,
    Map<String, dynamic> p,
    String actionId,
  ) {
    String text(String key) => p[key] as String;
    int number(String key) => (p[key] as num).toInt();
    List<CourseworkEntry> entries() => [
          for (final e in p['entries'] as List)
            CourseworkEntry.fromMap(Map<String, dynamic>.from(e as Map)),
        ];

    UhpabDocument file() =>
        UhpabDocument.fromMap(text('id'), p['document'] as Map);

    switch (type) {
      case PendingType.attendanceSave:
        final subjectId = text('subjectId');
        return AttendanceRepository().save(subjectId, {
          for (final s in p['students'] as List)
            (s as Map)['studentNumber'] as String: s['attendance'] == null
                ? null
                : Attendance.fromMap(subjectId, s['attendance'] as Map),
        });
      case PendingType.courseworkDrafts:
        return CourseworkRepository().saveDrafts(entries());
      case PendingType.courseworkPublish:
        final ready = entries();
        if (!ready.every((e) => e.marks.isComplete)) {
          throw const UnknownFailure('Some of these marks are incomplete.');
        }
        return CourseworkRepository().publish(ready);
      case PendingType.courseworkRecall:
        return CourseworkRepository().recall(entries());
      case PendingType.disciplineSave:
        return DisciplineRepository()
            .save(DisciplineCase.fromMap(text('id'), text('studentNumber'), p));
      case PendingType.placementSave:
        return PlacementRepository().save(
          text('studentNumber'),
          Placement.fromMap(text('id'), p['placement'] as Map),
        );
      case PendingType.placementDelete:
        return PlacementRepository().delete(text('studentNumber'), text('id'));
      case PendingType.uhpabUnitSave:
        return UhpabRepository().saveUnit(
          text('studentNumber'),
          UhpabUnit.fromMap(text('subjectId'), p['unit'] as Map),
        );
      case PendingType.uhpabUnitDelete:
        return UhpabRepository().deleteUnit(text('studentNumber'), text('subjectId'));
      case PendingType.uhpabFileSave:
        final document = file();
        // The stored path is built from the name, so it must be a safe one.
        if (UhpabDocument.safeName(document.name) != document.name) {
          throw const UnknownFailure('This file name is not allowed.');
        }
        return UhpabRepository().saveDocument(text('studentNumber'), document);
      case PendingType.uhpabFileDelete:
        final document = file();
        if (UhpabDocument.safeName(document.name) != document.name) {
          throw const UnknownFailure('This file name is not allowed.');
        }
        return UhpabRepository().deleteDocument(text('studentNumber'), document);
      case PendingType.uhpabSittingSave:
        return UhpabAttemptRepository().recordSitting(
          personId: text('personId'),
          studentNumber: text('studentNumber'),
          attempt: UhpabAttempt.fromMap(p['attempt'] as Map),
        );
      case PendingType.uhpabSittingCorrect:
        return UhpabAttemptRepository().correctSitting(
          personId: text('personId'),
          studentNumber: text('studentNumber'),
          corrected: UhpabAttempt.fromMap(p['attempt'] as Map),
          latest: p['latest'] == true,
          published: p['published'] == true,
          flagged: p['flagged'] == true,
        );
      case PendingType.uhpabRegistrationSave:
        return UhpabAttemptRepository().saveRegistration(
          text('studentNumber'),
          UhpabRegistration.fromRecord(
            Map<String, dynamic>.from(p['registration'] as Map),
          )!,
        );
      case PendingType.intakeCreate:
        return IntakeRepository().create(text('label'));
      case PendingType.intakeAdmission:
        return _withIntake(
          text('intakeId'),
          (repository, intake) =>
              repository.setAdmissionOpen(intake, p['open'] == true),
        );
      case PendingType.intakeVerify:
        return _withIntake(
          text('intakeId'),
          (repository, intake) => repository.markVerified(intake),
        );
      case PendingType.intakeSets:
        return _withIntake(
          text('intakeId'),
          (repository, intake) => repository.setSets(intake, {
            for (final e in (p['sets'] as Map).entries)
              SetSeries.values.byName(e.key as String): e.value as num,
          }),
        );
      case PendingType.studentAdmit:
        return StudentRepository().createStudentRecord(
          studentNumber: text('studentNumber'),
          name: text('name'),
          programType: ProgramType.values.byName(text('programType')),
          year: number('year'),
          semester: number('semester'),
          intake: text('intake'),
          setNumber: p['setNumber'] as num?,
        );
      case PendingType.studentReenter:
        return _reenter(p);
      case PendingType.studentNumberFormat:
        return StudentNumberRepository()
            .save(List<String>.from(p['formats'] as List));
      case PendingType.tutorAssign:
        return TutorRepository().assignTutorToSubject(
          tutorId: text('tutorId'),
          subjectId: text('subjectId'),
          topics: List<String>.from(p['topics'] as List? ?? const []),
        );
      case PendingType.tutorSuspend:
        return _suspendTutor(text('tutorId'), text('status'));
      case PendingType.tutorAudit:
        return AccountExitRepository()
            .markAuditReviewed(text('tutorId'), p['note'] as String? ?? '');
      case PendingType.heldHandOver:
        return AccountExitRepository()
            .handOver(text('contentId'), text('tutorId'));
      case PendingType.feeCreate:
        return _createFee(
          paymentNumber: text('paymentNumber'),
          studentNumber: text('studentNumber'),
          name: text('name'),
          programType: ProgramType.values.byName(text('programType')),
          year: number('year'),
          semester: number('semester'),
          tuition: number('tuition'),
        );
      case PendingType.feeTuition:
        return FeeRepository().setTuition(text('feeId'), number('tuition'));
      case PendingType.feePayment:
        return FeeRepository().recordPayment(
          text('feeId'),
          FeePayment(
            amount: number('amount'),
            method: PaymentMethod.values.byName(text('method')),
            reference: text('reference'),
          ),
          paymentId: actionId,
        );
      case PendingType.feeGuardians:
        return FeeRepository().setGuardians(
          text('paymentNumber'),
          List<String>.from(p['names'] as List),
        );
      case PendingType.feeAttachStudentNumber:
        return FeeRepository().attachStudentNumber(text('paymentNumber'), text('studentNumber'));
      case PendingType.studentStatus:
      case PendingType.studentBio:
      case PendingType.disciplineVerify:
      case PendingType.disciplineIgnore:
        return StudentRequestExecutor().apply(type, p);
      case PendingType.subjectDelete:
        return TrashRepository()
            .moveToTrash(kind: TrashKind.subject, id: text('id'));
      case PendingType.timetableDelete:
        return TrashRepository()
            .moveToTrash(kind: TrashKind.timetable, id: text('id'));
      case PendingType.assignmentRemove:
        return TrashRepository()
            .moveToTrash(kind: TrashKind.tutorAssignment, id: text('id'));
      case PendingType.subjectCreate:
      case PendingType.subjectUnits:
      case PendingType.subjectRename:
      case PendingType.subjectTopics:
      case PendingType.timetableCreate:
      case PendingType.timetableSave:
      case PendingType.timetableStatus:
      case PendingType.semesterDate:
      case PendingType.resultsPublish:
        return AcademicRequestExecutor().apply(type, p);
      // Everything the Deputy proposes.
      default:
        return DeputyRequestExecutor().apply(type, p);
    }
  }

  /// Suspends or reactivates as the Registrar; a suspended tutor is signed out.
  Future<void> _suspendTutor(String tutorId, String statusName) async {
    final status = AccountStatus.values.byName(statusName);
    await TutorRepository().updateTutorStatus(tutorId: tutorId, status: status);
    if (status != AccountStatus.active) {
      unawaited(AccessCleanup.cancel(tutorId));
    }
  }

  /// Runs [action] on the intake as it is now, so a change approved later
  /// meets the intake's current state (a verified intake cannot be reopened).
  Future<void> _withIntake(
    String id,
    Future<void> Function(IntakeRepository repository, Intake intake) action,
  ) async {
    final repository = IntakeRepository();
    final intake = await repository.get(id);
    if (intake == null) {
      throw const UnknownFailure('This intake no longer exists.');
    }
    await action(repository, intake);
  }

  /// Re-enters the student as they are now: if they were already re-entered or
  /// are no longer held, the repository refuses.
  Future<void> _reenter(Map<String, dynamic> p) async {
    final from = await StudentRepository().getById(p['fromId'] as String);
    if (from == null) {
      throw const UnknownFailure('This student record no longer exists.');
    }
    await StudentReentryRepository().reenter(
      from: from,
      newNumber: p['newNumber'] as String,
      intake: p['intake'] as String,
      setNumber: p['setNumber'] as num,
      year: (p['year'] as num).toInt(),
      semester: (p['semester'] as num).toInt(),
      reason: p['reason'] as String,
    );
  }

  /// Opens the record. If this request was already carried out (approving
  /// again after the decision failed to save), the same record is accepted.
  Future<void> _createFee({
    required String paymentNumber,
    required String studentNumber,
    required String name,
    required ProgramType programType,
    required int year,
    required int semester,
    required int tuition,
  }) async {
    final repository = FeeRepository();
    try {
      await repository.create(
        paymentNumber: paymentNumber,
        studentNumber: studentNumber,
        name: name,
        programType: programType,
        year: year,
        semester: semester,
        tuition: tuition,
      );
    } on FeeRecordExists {
      final found = await repository
          .watch(StudentFee.idFor(paymentNumber, year, semester))
          .first;
      final same = found != null &&
          found.name == name &&
          found.studentNumber == studentNumber &&
          found.programType == programType &&
          found.tuition == tuition;
      if (!same) rethrow;
    }
  }
}
