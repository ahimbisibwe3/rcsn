part of 'reentry.dart';

/// One move of a person between student numbers, or out of the school. Written
/// once and never edited.
class MovementEntry {
  final MovementKind kind;
  final String personId;
  final String studentName;
  final String fromNumber;

  /// The new number; null for a transfer out or a termination.
  final String? toNumber;
  final num? fromSet;
  final num? toSet;
  final int? toYear;
  final int? toSemester;

  /// The reason, or the UHPAB letter reference of a transfer out.
  final String reason;

  const MovementEntry({
    required this.kind,
    required this.personId,
    required this.studentName,
    required this.fromNumber,
    this.toNumber,
    this.fromSet,
    this.toSet,
    this.toYear,
    this.toSemester,
    required this.reason,
  });

  /// The history line for a student leaving the school: a transfer out (the
  /// reason is the UHPAB letter reference) or a termination by the Registrar.
  /// Null for any other status.
  static MovementEntry? leaving({
    required StudentStatus status,
    required String personId,
    required String studentName,
    required String fromNumber,
    num? fromSet,
    String? transferLetter,
  }) {
    final MovementKind kind;
    final String reason;
    if (status == StudentStatus.transferredOut) {
      kind = MovementKind.transferOut;
      reason = 'UHPAB letter ${transferLetter ?? ''}'.trim();
    } else if (status == StudentStatus.courseTerminated) {
      kind = MovementKind.termination;
      reason = 'Terminated by the Registrar.';
    } else {
      return null;
    }
    return MovementEntry(
      kind: kind,
      personId: personId,
      studentName: studentName,
      fromNumber: fromNumber,
      fromSet: fromSet,
      reason: reason,
    );
  }

  /// What is stored, without the stamps.
  Map<String, Object> toMap() => {
        'kind': kind.name,
        'personId': personId,
        'studentName': studentName,
        'fromNumber': fromNumber,
        if (toNumber != null) 'toNumber': toNumber!,
        if (fromSet != null) 'fromSet': fromSet!,
        if (toSet != null) 'toSet': toSet!,
        if (toYear != null) 'toYear': toYear!,
        if (toSemester != null) 'toSemester': toSemester!,
        'reason': reason,
      };

  /// Null if [data] is not a valid entry.
  static MovementEntry? fromMap(Map<String, dynamic> data) {
    final kind = MovementKind.parse(data['kind']);
    if (kind == null) return null;
    return MovementEntry(
      kind: kind,
      personId: data['personId'] as String? ?? '',
      studentName: data['studentName'] as String? ?? '',
      fromNumber: data['fromNumber'] as String? ?? '',
      toNumber: data['toNumber'] as String?,
      fromSet: data['fromSet'] as num?,
      toSet: data['toSet'] as num?,
      toYear: (data['toYear'] as num?)?.toInt(),
      toSemester: (data['toSemester'] as num?)?.toInt(),
      reason: data['reason'] as String? ?? '',
    );
  }

  /// The line printed on a transcript: the move and why.
  String get historyLine {
    final set = toSet == null ? '' : ', Set ${Intake.formatSet(toSet!)}';
    return '$summary$set (${reason.trim()})';
  }

  /// One line for the history, for example
  /// `Pushed back and re-entered: ADM-JULY26-CN-009 to ADM-JAN27-CN-004`.
  String get summary {
    final to = toNumber;
    final moved = to == null ? fromNumber : '$fromNumber to $to';
    return '${kind.label}: $moved';
  }
}
