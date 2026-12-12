import '../../core/constants/academic_structure.dart';
import '../../core/constants/track_rules.dart';
import 'lifecycle_log.dart';
import 'student_status.dart';
import 'uhpab_attempt.dart';
import 'uhpab_registration.dart';

/// Papers failed or missed in one semester that push a student back (before
/// the gate semester).
const int kPushbackPapers = 3;

/// What publishing does to a student's status.
enum PublishChange {
  none('No change', null, null),
  pushback('Pushed back', StudentStatus.pushedBack, LogKind.pushback),
  termination(
    'Course terminated',
    StudentStatus.courseTerminated,
    LogKind.termination,
  ),
  completed('Completed course', StudentStatus.completedCourse, LogKind.completed),
  retake('Retake', StudentStatus.retake, LogKind.retake);

  final String label;
  final StudentStatus? status;
  final LogKind? logKind;
  const PublishChange(this.label, this.status, this.logKind);
}

/// One student with a registration for the semester being published.
class PublishStudent {
  /// The student record's ID.
  final String id;
  final String personId;
  final String studentNumber;
  final String name;
  final ProgramType programType;
  final StudentStatus status;
  final UhpabRegistration registration;

  /// The person's ledger, with old marks read as attempt 1.
  final AttemptsLedger ledger;

  const PublishStudent({
    required this.id,
    required this.personId,
    required this.studentNumber,
    required this.name,
    required this.programType,
    required this.status,
    required this.registration,
    required this.ledger,
  });
}

/// What publishing would do for one student.
class PublishOutcome {
  final PublishStudent student;

  /// Registered papers with no result: added to the ledger as missed (and
  /// published with it). A missed paper uses no attempt.
  final List<UhpabAttempt> missed;

  /// Stored entries of this sitting that are still unpublished.
  final List<UhpabAttempt> toPublish;

  /// The status change; [PublishChange.none] if the student is not enrolled
  /// or already has that status.
  final PublishChange change;

  /// Why [change] happens.
  final String? reason;

  /// Papers still to be passed after this sitting, carried as retakes.
  final int retakesCarried;

  const PublishOutcome({
    required this.student,
    required this.missed,
    required this.toPublish,
    required this.change,
    required this.reason,
    required this.retakesCarried,
  });

  bool get hasWork =>
      missed.isNotEmpty || toPublish.isNotEmpty || change != PublishChange.none;

  /// Every automatic change, each with its reason.
  List<LifecycleLogEntry> logEntries(String semesterKey) => [
        for (final m in missed)
          LifecycleLogEntry(
            kind: LogKind.missed,
            personId: student.personId,
            studentNumber: student.studentNumber,
            studentName: student.name,
            semesterKey: semesterKey,
            reason: '${m.subjectName} was registered but has no result, so it '
                'is missed. It uses no attempt and is carried as a retake.',
          ),
        if (change.logKind != null)
          LifecycleLogEntry(
            kind: change.logKind!,
            personId: student.personId,
            studentNumber: student.studentNumber,
            studentName: student.name,
            semesterKey: semesterKey,
            reason: reason!,
          ),
      ];
}

/// Applies the rules that run on publish to one student: papers registered
/// with no result become missed; a third failed attempt at a paper ends the
/// course; in the final semester everything passed completes the course and
/// anything else is a retake; at the gate semester any retake is a pushback;
/// before it three papers failed or missed in the semester are. After the gate
/// nobody is pushed back, only given retakes. Only an enrolled student's
/// status changes.
PublishOutcome evaluatePublish(PublishStudent student) {
  final registration = student.registration;
  final year = registration.sittingYear;
  final semester = registration.sittingSemester;
  final registered = {for (final p in registration.papers) p.subjectId};
  bool isThisSitting(UhpabAttempt a) =>
      !a.legacy &&
      a.sittingYear == year &&
      a.sittingSemester == semester &&
      registered.contains(a.subjectId);

  final missed = [
    for (final p in registration.papers)
      if (!student.ledger.recordedFor(p.subjectId, year, semester))
        UhpabAttempt.missed(
          subjectId: p.subjectId,
          subjectName: p.subjectName,
          year: p.year,
          semester: p.semester,
          sitting: student.ledger.nextSitting(p.subjectId),
          sittingYear: year,
          sittingSemester: semester,
        ).asPublished(),
  ];
  final toPublish = [
    for (final a in student.ledger.attempts)
      if (isThisSitting(a) && !a.published) a,
  ];

  final after = student.ledger.withAdded(missed);
  final sat = after.attempts.where(isThisSitting).toList();
  final failed = sat.where((a) => a.outcome != SittingOutcome.pass).length;
  final thirdFails = [
    for (final a in sat)
      if (a.outcome == SittingOutcome.fail && after.exhausted(a.subjectId))
        a.subjectName,
  ];
  final carried = after.carried();
  final carriedNames = carried.map((a) => a.subjectName).join(', ');

  final type = student.programType;
  final place = placeNumber(type, year, semester);
  final gate = kGateSemester[type]!;
  final gatePlace = placeNumber(type, gate.year, gate.semester);
  final last = finalSemesterOf(type);

  var change = PublishChange.none;
  String? reason;
  if (thirdFails.isNotEmpty) {
    change = PublishChange.termination;
    reason = 'Failed ${thirdFails.join(', ')} for the third time.';
  } else if (year == last.year && semester == last.semester) {
    if (carried.isEmpty) {
      change = PublishChange.completed;
      reason = 'Passed every paper in the final semester.';
    } else {
      change = PublishChange.retake;
      reason = 'Final semester: still to pass $carriedNames.';
    }
  } else if (place == gatePlace && carried.isNotEmpty) {
    change = PublishChange.pushback;
    reason = 'Gate semester (Year ${gate.year}, Semester ${gate.semester}): '
        'a retake is a pushback. Still to pass $carriedNames.';
  } else if (place < gatePlace && failed >= kPushbackPapers) {
    change = PublishChange.pushback;
    reason = '$failed papers failed or missed in the semester '
        '($kPushbackPapers pushes a student back).';
  }

  // Only an enrolled student changes, and only to a status they do not have.
  if (!student.status.isEnrolled || change.status == student.status) {
    change = PublishChange.none;
    reason = null;
  }

  return PublishOutcome(
    student: student,
    missed: missed,
    toPublish: toPublish,
    change: change,
    reason: reason,
    retakesCarried: carried.length,
  );
}

/// Everything publishing would do, for the Registrar to read before
/// confirming.
class PublishPlan {
  final List<PublishOutcome> outcomes;
  const PublishPlan(this.outcomes);

  /// Students publishing does something for.
  List<PublishOutcome> get work => [
        for (final o in outcomes)
          if (o.hasWork) o,
      ];

  List<PublishOutcome> withChange(PublishChange change) => [
        for (final o in work)
          if (o.change == change) o,
      ];

  int get missedPapers => work.fold(0, (n, o) => n + o.missed.length);

  /// Papers carried as retakes by the students publishing touches.
  int get retakePapers => work.fold(0, (n, o) => n + o.retakesCarried);

  /// For example `3 pushbacks, 1 termination, 12 retakes`.
  String get headline {
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final parts = [
      for (final (change, one, many) in const [
        (PublishChange.pushback, 'pushback', 'pushbacks'),
        (PublishChange.termination, 'termination', 'terminations'),
        (PublishChange.completed, 'completed course', 'completed courses'),
        (PublishChange.retake, 'student on retake', 'students on retake'),
      ])
        if (withChange(change).isNotEmpty)
          count(withChange(change).length, one, many),
      if (retakePapers > 0) count(retakePapers, 'retake', 'retakes'),
    ];
    return parts.isEmpty ? 'No automatic changes' : parts.join(', ');
  }
}
