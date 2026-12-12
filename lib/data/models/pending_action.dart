import 'package:cloud_firestore/cloud_firestore.dart';

/// The people whose subordinates' work can need approval. The Principal's
/// subordinate is the Deputy, known by role rather than a granted one.
enum Senior {
  principal('Principal', 'deputyPrincipal'),
  registrar('Registrar', 'registrarAssistant'),
  bursar('Bursar', 'bursarAssistant');

  final String label;

  /// The role (in the staff record's `roles`) of this senior's assistants.
  final String assistantRole;

  const Senior(this.label, this.assistantRole);
}

/// Everything an assistant can propose. [wire] is what is stored.
enum PendingType {
  attendanceSave('attendance.save', Senior.registrar, 'Attendance'),
  courseworkDrafts('coursework.drafts', Senior.registrar, 'Coursework drafts'),
  courseworkPublish('coursework.publish', Senior.registrar, 'Publish results'),
  courseworkRecall('coursework.recall', Senior.registrar, 'Recall results'),
  disciplineSave('discipline.save', Senior.registrar, 'Disciplinary case'),
  placementSave('placement.save', Senior.registrar, 'Clinical placement'),
  placementDelete('placement.delete', Senior.registrar, 'Remove placement'),
  uhpabUnitSave('uhpab.unitSave', Senior.registrar, 'UHPAB mark'),
  uhpabUnitDelete('uhpab.unitDelete', Senior.registrar, 'Remove UHPAB mark'),
  uhpabFileSave('uhpab.fileSave', Senior.registrar, 'UHPAB result file'),
  uhpabFileDelete(
    'uhpab.fileDelete',
    Senior.registrar,
    'Delete UHPAB result file',
  ),
  uhpabSittingSave('uhpab.sittingSave', Senior.registrar, 'UHPAB sitting'),
  uhpabSittingCorrect(
    'uhpab.sittingCorrect',
    Senior.registrar,
    'Correct UHPAB mark',
  ),
  uhpabRegistrationSave(
    'uhpab.registrationSave',
    Senior.registrar,
    'UHPAB registration',
  ),
  intakeCreate('intake.create', Senior.registrar, 'Open intake'),
  intakeAdmission('intake.admission', Senior.registrar, 'Intake admission'),
  intakeVerify('intake.verify', Senior.registrar, 'Mark intake verified'),
  intakeSets('intake.sets', Senior.registrar, 'Intake sets'),
  studentAdmit('student.admit', Senior.registrar, 'Register student'),
  studentReenter('student.reenter', Senior.registrar, 'Re-enter student'),
  studentNumberFormat(
    'studentNumber.format',
    Senior.registrar,
    'Student number format',
  ),
  studentStatus('student.status', Senior.registrar, 'Change student status'),
  studentBio('student.bio', Senior.registrar, 'Edit student bio data'),
  disciplineVerify(
    'discipline.verify',
    Senior.registrar,
    'Verify discipline report',
  ),
  tutorAssign('tutor.assign', Senior.registrar, 'Assign tutor to subject'),
  tutorSuspend('tutor.suspend', Senior.registrar, 'Suspend or reactivate tutor'),
  tutorAudit('tutor.audit', Senior.registrar, 'Sign off departed tutor audit'),
  heldHandOver('held.handOver', Senior.registrar, 'Hand over held file'),
  subjectCreate('subject.create', Senior.registrar, 'Add subject'),
  subjectUnits('subject.units', Senior.registrar, 'Add standard subjects'),
  subjectRename('subject.rename', Senior.registrar, 'Rename subject'),
  subjectTopics('subject.topics', Senior.registrar, 'Subject topics'),
  timetableCreate('timetable.create', Senior.registrar, 'New timetable'),
  timetableSave('timetable.save', Senior.registrar, 'Edit timetable'),
  timetableStatus('timetable.status', Senior.registrar, 'Publish timetable'),
  semesterDate('semester.date', Senior.registrar, 'Semester calendar'),
  resultsPublish('results.publish', Senior.registrar, 'Publish UHPAB results'),
  subjectDelete('subject.delete', Senior.registrar, 'Delete subject'),
  timetableDelete('timetable.delete', Senior.registrar, 'Delete timetable'),
  assignmentRemove(
    'assignment.remove',
    Senior.registrar,
    'Remove tutor assignment',
  ),
  disciplineIgnore('discipline.ignore', Senior.registrar, 'Ignore report'),
  feeCreate('fee.create', Senior.bursar, 'Open fee record'),
  feeTuition('fee.tuition', Senior.bursar, 'Change tuition'),
  feePayment('fee.payment', Senior.bursar, 'Record payment'),
  feeGuardians('fee.guardians', Senior.bursar, 'Guardian names'),
  feeAttachStudentNumber('fee.attachStudentNumber', Senior.bursar, 'Attach student number'),
  staffStatus('staff.status', Senior.principal, 'Suspend or reactivate staff'),
  staffDetails('staff.details', Senior.principal, 'Edit staff details'),
  staffRoles('staff.roles', Senior.principal, 'Change staff roles'),
  staffClear('staff.clear', Senior.principal, 'Clear staff record'),
  positionAdd('position.add', Senior.principal, 'Add position'),
  positionRemove('position.remove', Senior.principal, 'Remove position'),
  applicationApprove('application.approve', Senior.principal, 'Approve application'),
  applicationReject('application.reject', Senior.principal, 'Reject application'),
  tutorStatus('tutor.status', Senior.principal, 'Tutor status'),
  tutorReject('tutor.reject', Senior.principal, 'Reject tutor'),
  tutorHoldFiles('tutor.holdFiles', Senior.principal, 'Hold tutor files'),
  tutorClear('tutor.clear', Senior.principal, 'Clear tutor record'),
  postReview('post.review', Senior.principal, 'Review post'),
  postRemove('post.remove', Senior.principal, 'Remove post'),
  postPublish('post.publish', Senior.principal, 'Publish post'),
  registrationSwitch('registration.switch', Senior.principal, 'Self-registration'),
  reportRelease('report.release', Senior.principal, 'Release report');

  final String wire;
  final Senior senior;
  final String label;

  const PendingType(this.wire, this.senior, this.label);

  static PendingType? fromWire(Object? wire) {
    for (final t in values) {
      if (t.wire == wire) return t;
    }
    return null;
  }
}

enum PendingStatus {
  pending('Waiting'),
  approved('Approved'),
  rejected('Rejected');

  final String label;
  const PendingStatus(this.label);
}

/// True only for a subordinate (an assistant, or the Deputy) while [senior]'s
/// Auto-verify is off (missing = on).
bool needsVerification({
  required Senior senior,
  required String? role,
  required List<Object?> roles,
  required Map<String, dynamic>? switches,
}) =>
    role != senior.name &&
    (senior == Senior.principal
        ? role == senior.assistantRole
        : roles.contains(senior.assistantRole)) &&
    !autoVerifyOn(switches, senior);

bool autoVerifyOn(Map<String, dynamic>? switches, Senior senior) =>
    switches?[senior.name] != false;

/// Every value, so the senior sees exactly what will be written.
List<String> describePayload(Object? value, [String indent = '']) {
  final entries = value is Map
      ? [for (final e in value.entries) ('${e.key}', e.value as Object?)]
      : value is List
          ? [for (var i = 0; i < value.length; i++) ('${i + 1}', value[i] as Object?)]
          : <(String, Object?)>[];
  // A list keeps its order.
  if (value is Map) entries.sort((a, b) => a.$1.compareTo(b.$1));
  return [
    for (final (key, item) in entries)
      if (item is Map || item is List) ...[
        '$indent$key:',
        ...describePayload(item, '$indent    '),
      ] else
        '$indent$key: ${item ?? '(removed)'}',
  ];
}

/// One entry in `pending_actions`.
class PendingAction {
  final String id;
  final Senior senior;

  /// Null if this version of the app does not know the stored type.
  final PendingType? type;
  final String target;
  final String summary;
  final Map<String, dynamic> payload;
  final String requestedBy;
  final String requestedByName;
  final PendingStatus status;
  final String reason;
  final DateTime? createdAt;

  const PendingAction({
    required this.id,
    required this.senior,
    required this.type,
    required this.target,
    required this.summary,
    required this.payload,
    required this.requestedBy,
    required this.requestedByName,
    required this.status,
    this.reason = '',
    this.createdAt,
  });

  /// A type that belongs to the other senior is never carried out.
  bool get canApprove => type != null && type!.senior == senior;

  factory PendingAction.fromMap(String id, Map<String, dynamic> data) =>
      PendingAction(
        id: id,
        senior: Senior.values.byName(data['senior'] as String),
        type: PendingType.fromWire(data['type']),
        target: data['target'] as String,
        summary: data['summary'] as String,
        payload: Map<String, dynamic>.from(data['payload'] as Map),
        requestedBy: data['requestedBy'] as String,
        requestedByName: data['requestedByName'] as String,
        status: PendingStatus.values.byName(data['status'] as String),
        reason: data['reason'] as String? ?? '',
        createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      );
}
