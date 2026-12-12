import '../../core/constants/academic_structure.dart';
import 'intake.dart';
import 'student_record.dart';
import 'student_status.dart';

/// Why a student is re-entered under a new record and student number.
enum ReentryKind {
  pushback('Pushback', 'pushback'),
  returnFromLeave('Return from leave', 'returnFromLeave');

  final String label;

  /// What is stored in the movement history.
  final String wire;
  const ReentryKind(this.label, this.wire);

  /// The status a held student has before this kind of re-entry.
  StudentStatus get fromStatus => this == pushback
      ? StudentStatus.pushedBack
      : StudentStatus.onLeave;

  /// Null if [status] is not one that waits for re-entry.
  static ReentryKind? forStatus(StudentStatus status) {
    for (final k in values) {
      if (k.fromStatus == status) return k;
    }
    return null;
  }
}

/// What a movement history entry records.
enum MovementKind {
  pushback('Pushed back and re-entered'),
  returnFromLeave('Returned from leave'),
  transferOut('Transferred out'),
  termination('Course terminated');

  final String label;
  const MovementKind(this.label);

  static MovementKind? parse(Object? wire) {
    for (final k in values) {
      if (k.name == wire) return k;
    }
    return null;
  }
}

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

/// The rules for a re-entry.
class ReentryRules {
  ReentryRules._();

  /// The set a pushed-back student joins: the next junior set as x.5, so 15
  /// becomes 15.5 and a second pushback makes it 16.5.
  static num nextSet(num current) =>
      current == current.roundToDouble() ? current + 0.5 : current + 1;

  /// The series' set that has to exist before the student can join: the next
  /// whole set above [set] (16 for 15.5).
  static int juniorSetOf(num set) => set.ceil();

  /// The intake whose set in [track]'s series is [set]; null if no intake has
  /// that set yet.
  static Intake? intakeWithSet(
    Iterable<Intake> intakes,
    ProgramType track,
    num set,
  ) {
    for (final intake in intakes) {
      if (intake.setFor(track) == set) return intake;
    }
    return null;
  }

  /// The class to suggest for a re-entry: the class most of the active
  /// students of [peers] (the junior set, in the same track) are in now, the
  /// earlier class on a tie. With no such students it is the class [from] was
  /// held at, and failing that Year 1, Semester 1.
  static ({int year, int semester, bool fromPeers}) suggestClass({
    required StudentRecord from,
    required Iterable<StudentRecord> peers,
  }) {
    final perYear = kTrackDefinitions[from.programType]!.semestersPerYear;
    bool valid(int year, int semester) =>
        semester >= 1 && semester <= (perYear[year] ?? 0);

    final counts = <(int, int), int>{};
    for (final p in peers) {
      if (p.status != StudentStatus.active ||
          p.programType != from.programType ||
          !valid(p.year, p.semester)) {
        continue;
      }
      counts.update((p.year, p.semester), (n) => n + 1, ifAbsent: () => 1);
    }
    if (counts.isNotEmpty) {
      final best = counts.entries.reduce((a, b) {
        if (a.value != b.value) return a.value > b.value ? a : b;
        final bEarlier = a.key.$1 != b.key.$1
            ? b.key.$1 < a.key.$1
            : b.key.$2 < a.key.$2;
        return bEarlier ? b : a;
      });
      return (year: best.key.$1, semester: best.key.$2, fromPeers: true);
    }
    return valid(from.year, from.semester)
        ? (year: from.year, semester: from.semester, fromPeers: false)
        : (year: 1, semester: 1, fromPeers: false);
  }

  /// Where a held student stands for re-entry.
  static ReentryStatus statusOf(StudentRecord student, Iterable<Intake> intakes) {
    final kind = ReentryKind.forStatus(student.status);
    if (kind == null) return const ReentryStatus.notHeld();
    // A return from leave is not tied to a set: the Registrar picks the
    // intake. A pushback needs the junior set to exist.
    if (kind == ReentryKind.returnFromLeave) {
      return ReentryStatus.ready(kind, null);
    }
    final current = student.setNumber;
    if (current == null) return ReentryStatus.needsSet(kind);
    final target = nextSet(current);
    final junior = juniorSetOf(target);
    final intake = intakeWithSet(intakes, student.programType, junior);
    return intake == null
        ? ReentryStatus.pending(kind, junior)
        : ReentryStatus.ready(kind, intake);
  }
}

enum ReentryState { notHeld, needsSet, pending, ready }

/// The result of [ReentryRules.statusOf].
class ReentryStatus {
  final ReentryState state;
  final ReentryKind? kind;

  /// The whole set that does not exist yet, when [state] is pending.
  final int? missingSet;

  /// The intake to join, when it is known.
  final Intake? intake;

  const ReentryStatus._(this.state, this.kind, this.missingSet, this.intake);
  const ReentryStatus.notHeld() : this._(ReentryState.notHeld, null, null, null);
  const ReentryStatus.needsSet(ReentryKind kind)
      : this._(ReentryState.needsSet, kind, null, null);
  const ReentryStatus.pending(ReentryKind kind, int missing)
      : this._(ReentryState.pending, kind, missing, null);
  const ReentryStatus.ready(ReentryKind kind, Intake? intake)
      : this._(ReentryState.ready, kind, null, intake);

  bool get canReenter => state == ReentryState.ready;

  /// Shown on the pending list.
  String get note {
    switch (state) {
      case ReentryState.notHeld:
        return 'Not waiting for re-entry.';
      case ReentryState.needsSet:
        return 'Type this student\'s set first.';
      case ReentryState.pending:
        return 'Waiting: Set $missingSet has not been entered yet.';
      case ReentryState.ready:
        return intake == null
            ? 'Ready: choose the intake.'
            : 'Ready: joins ${intake!.label}.';
    }
  }
}
