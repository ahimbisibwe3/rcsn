import 'uhpab.dart';

/// How one UHPAB sitting of a paper went.
enum SittingOutcome {
  pass('Pass'),
  fail('Fail'),
  missed('Missed');

  final String label;
  const SittingOutcome(this.label);

  static SittingOutcome? parse(Object? wire) {
    for (final o in values) {
      if (o.name == wire) return o;
    }
    return null;
  }

  /// A missed paper is not a failure and uses no attempt.
  bool get usesAttempt => this != missed;
}

/// Failed attempts on one paper that end the student's course (applied when
/// results are published).
const int kFailedAttemptsLimit = 3;

/// One entry of the attempts ledger: one UHPAB sitting of one paper. UHPAB
/// sittings only, never coursework or school exams.
class UhpabAttempt {
  final String subjectId;
  final String subjectName;

  /// The paper's place in the programme.
  final int year;
  final int semester;

  /// Counts this paper's stored entries from 1; part of the entry's ID. 0 for
  /// a [legacy] entry, which is never stored.
  final int sitting;

  /// The student's class when the paper was sat.
  final int sittingYear;
  final int sittingSemester;

  final SittingOutcome outcome;

  /// Null for a missed paper.
  final double? mark;

  /// 1, 2, 3...; null for a missed paper, which uses none.
  final int? attempt;

  /// A mark typed before the ledger existed, counted as attempt 1.
  final bool legacy;

  /// The Registrar has published this sitting. Final: a later correction is
  /// flagged by [corrected], never undone silently.
  final bool published;

  /// The mark was corrected after it was published.
  final bool corrected;

  const UhpabAttempt._({
    required this.subjectId,
    required this.subjectName,
    required this.year,
    required this.semester,
    required this.sitting,
    required this.sittingYear,
    required this.sittingSemester,
    required this.outcome,
    required this.mark,
    required this.attempt,
    required this.legacy,
    this.published = false,
    this.corrected = false,
  });

  /// A paper that was sat. The outcome follows the mark ([kUhpabPass]).
  factory UhpabAttempt.sat({
    required String subjectId,
    required String subjectName,
    required int year,
    required int semester,
    required int sitting,
    required int sittingYear,
    required int sittingSemester,
    required double mark,
    required int attempt,
  }) =>
      UhpabAttempt._(
        subjectId: subjectId,
        subjectName: subjectName,
        year: year,
        semester: semester,
        sitting: sitting,
        sittingYear: sittingYear,
        sittingSemester: sittingSemester,
        outcome: mark < kUhpabPass ? SittingOutcome.fail : SittingOutcome.pass,
        mark: mark,
        attempt: attempt,
        legacy: false,
      );

  /// A registered paper the student did not sit.
  factory UhpabAttempt.missed({
    required String subjectId,
    required String subjectName,
    required int year,
    required int semester,
    required int sitting,
    required int sittingYear,
    required int sittingSemester,
  }) =>
      UhpabAttempt._(
        subjectId: subjectId,
        subjectName: subjectName,
        year: year,
        semester: semester,
        sitting: sitting,
        sittingYear: sittingYear,
        sittingSemester: sittingSemester,
        outcome: SittingOutcome.missed,
        mark: null,
        attempt: null,
        legacy: false,
      );

  /// An existing mark becomes attempt 1.
  factory UhpabAttempt.fromLegacyUnit(UhpabUnit unit) => UhpabAttempt._(
        subjectId: unit.subjectId,
        subjectName: unit.subjectName,
        year: unit.year,
        semester: unit.semester,
        sitting: 0,
        sittingYear: unit.year,
        sittingSemester: unit.semester,
        outcome:
            unit.mark < kUhpabPass ? SittingOutcome.fail : SittingOutcome.pass,
        mark: unit.mark,
        attempt: 1,
        legacy: true,
        published: unit.published,
      );

  /// This entry, published.
  UhpabAttempt asPublished() => UhpabAttempt._(
        subjectId: subjectId,
        subjectName: subjectName,
        year: year,
        semester: semester,
        sitting: sitting,
        sittingYear: sittingYear,
        sittingSemester: sittingSemester,
        outcome: outcome,
        mark: mark,
        attempt: attempt,
        legacy: legacy,
        published: true,
        corrected: corrected,
      );

  /// The entry's ID: `<subjectId>_<sitting>`. Matches the rules.
  String get id => '${subjectId}_$sitting';

  factory UhpabAttempt.fromMap(Map data) => UhpabAttempt._(
        subjectId: data['subjectId'] as String,
        subjectName: data['subjectName'] as String,
        year: (data['year'] as num).toInt(),
        semester: (data['semester'] as num).toInt(),
        sitting: (data['sitting'] as num).toInt(),
        sittingYear: (data['sittingYear'] as num).toInt(),
        sittingSemester: (data['sittingSemester'] as num).toInt(),
        outcome: SittingOutcome.parse(data['outcome']) ?? SittingOutcome.missed,
        mark: (data['mark'] as num?)?.toDouble(),
        attempt: (data['attempt'] as num?)?.toInt(),
        legacy: false,
        published: data['published'] == true,
        corrected: data['corrected'] == true,
      );

  /// What is stored, without the student number and the stamps.
  Map<String, Object> toMap() => {
        'subjectId': subjectId,
        'subjectName': subjectName,
        'year': year,
        'semester': semester,
        'sitting': sitting,
        'sittingYear': sittingYear,
        'sittingSemester': sittingSemester,
        'outcome': outcome.name,
        if (mark != null) 'mark': mark!,
        if (attempt != null) 'attempt': attempt!,
        if (published) 'published': true,
        if (corrected) 'corrected': true,
      };

  String get markLabel {
    final m = mark;
    if (m == null) return '';
    return m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1);
  }

  /// For example `45 · Fail` or `Missed`.
  String get summary =>
      mark == null ? outcome.label : '$markLabel · ${outcome.label}';
}

/// Every sitting of a student's papers, with what is carried forward.
class AttemptsLedger {
  /// Oldest first within each paper, papers in class order.
  final List<UhpabAttempt> attempts;

  const AttemptsLedger._(this.attempts);

  /// [stored] entries, plus each of [units] as attempt 1 where the ledger has
  /// no attempt 1 for that paper yet.
  factory AttemptsLedger.merge({
    required Iterable<UhpabAttempt> stored,
    Iterable<UhpabUnit> units = const [],
  }) {
    final entries = stored.toList();
    final hasFirst = {
      for (final a in entries)
        if (a.attempt == 1) a.subjectId,
    };
    final all = [
      ...entries,
      for (final u in units)
        if (!hasFirst.contains(u.subjectId)) UhpabAttempt.fromLegacyUnit(u),
    ]..sort(_inOrder);
    return AttemptsLedger._(List.unmodifiable(all));
  }

  static int _inOrder(UhpabAttempt a, UhpabAttempt b) {
    if (a.year != b.year) return a.year - b.year;
    if (a.semester != b.semester) return a.semester - b.semester;
    final byName = a.subjectName.compareTo(b.subjectName);
    if (byName != 0) return byName;
    final bySubject = a.subjectId.compareTo(b.subjectId);
    return bySubject != 0 ? bySubject : a.sitting - b.sitting;
  }

  /// This ledger with [added] entries as well (before they are stored).
  AttemptsLedger withAdded(Iterable<UhpabAttempt> added) =>
      AttemptsLedger._(
        List.unmodifiable(<UhpabAttempt>[...attempts, ...added]..sort(_inOrder)),
      );

  static const AttemptsLedger empty = AttemptsLedger._([]);

  List<UhpabAttempt> forPaper(String subjectId) =>
      [for (final a in attempts) if (a.subjectId == subjectId) a];

  /// Passes and fails; a missed paper uses none.
  int attemptsUsed(String subjectId) =>
      forPaper(subjectId).where((a) => a.outcome.usesAttempt).length;

  int failedAttempts(String subjectId) =>
      forPaper(subjectId).where((a) => a.outcome == SittingOutcome.fail).length;

  bool passed(String subjectId) =>
      forPaper(subjectId).any((a) => a.outcome == SittingOutcome.pass);

  /// Failed [kFailedAttemptsLimit] times: no more sittings.
  bool exhausted(String subjectId) =>
      failedAttempts(subjectId) >= kFailedAttemptsLimit;

  /// The number for this paper's next stored entry.
  int nextSitting(String subjectId) =>
      forPaper(subjectId).fold<int>(
        0,
        (most, a) => a.sitting > most ? a.sitting : most,
      ) +
      1;

  /// The attempt a sat paper would be, if it were recorded now.
  int nextAttempt(String subjectId) => attemptsUsed(subjectId) + 1;

  /// Whether [subjectId] was already recorded for the sitting in that class.
  bool recordedFor(String subjectId, int sittingYear, int sittingSemester) =>
      forPaper(subjectId).any((a) =>
          !a.legacy &&
          a.sittingYear == sittingYear &&
          a.sittingSemester == sittingSemester);

  /// One entry (the latest) for each paper still to be passed: failed or
  /// missed, not passed, and not out of attempts. These are carried as
  /// retakes.
  List<UhpabAttempt> carried() {
    final latest = <String, UhpabAttempt>{};
    for (final a in attempts) {
      latest[a.subjectId] = a;
    }
    return [
      for (final a in latest.values)
        if (!passed(a.subjectId) && !exhausted(a.subjectId)) a,
    ];
  }
}
