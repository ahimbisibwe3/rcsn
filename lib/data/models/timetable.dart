import 'package:cloud_firestore/cloud_firestore.dart';
import 'timetable_cell.dart';
import 'timetable_enums.dart';

export 'timetable_cell.dart';
export 'timetable_enums.dart';

part 'timetable_grid_edits.dart';
part 'timetable_maps.dart';

/// Grid timetable stored in ONE document (under 1 MiB). Immutable.
class Timetable {
  static const int maxRows = 60;
  static const int maxCols = 20;
  static const int minColWidth = 60;
  static const int maxColWidth = 320;
  static const int defaultColWidth = 120;
  static const int maxFootnotes = 12;

  final String id;
  final String title;
  final String subtitle;
  final String academicYear;

  /// ProgramType name, or '' for "all programs".
  final String programType;

  /// 0 means "all years" / "all semesters".
  final int year;
  final int semester;

  final TimetableType type;
  final TimetableAudience audience;
  final TimetableStatus status;
  final int rows;
  final int cols;
  final List<int> colWidths;

  /// Keyed "r{row}c{col}", zero-based. Missing key = plain empty box.
  final Map<String, TimetableCell> cells;
  final List<String> footnotes;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? publishedAt;

  const Timetable({
    this.id = '',
    required this.title,
    this.subtitle = '',
    this.academicYear = '',
    this.programType = '',
    this.year = 0,
    this.semester = 0,
    required this.type,
    this.audience = TimetableAudience.staff,
    this.status = TimetableStatus.draft,
    required this.rows,
    required this.cols,
    required this.colWidths,
    required this.cells,
    this.footnotes = const [],
    this.createdBy = '',
    this.createdAt,
    this.updatedAt,
    this.publishedAt,
  });

  static final RegExp _keyPattern = RegExp(r'^r(\d+)c(\d+)$');
  static String key(int row, int col) => 'r${row}c$col';

  bool get isPublished => status == TimetableStatus.published;

  TimetableCell cell(int row, int col) =>
      cells[key(row, col)] ?? const TimetableCell();

  Timetable copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? academicYear,
    String? programType,
    int? year,
    int? semester,
    TimetableType? type,
    TimetableAudience? audience,
    TimetableStatus? status,
    int? rows,
    int? cols,
    List<int>? colWidths,
    Map<String, TimetableCell>? cells,
    List<String>? footnotes,
  }) {
    return Timetable(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      academicYear: academicYear ?? this.academicYear,
      programType: programType ?? this.programType,
      year: year ?? this.year,
      semester: semester ?? this.semester,
      type: type ?? this.type,
      audience: audience ?? this.audience,
      status: status ?? this.status,
      rows: rows ?? this.rows,
      cols: cols ?? this.cols,
      colWidths: colWidths ?? this.colWidths,
      cells: cells ?? this.cells,
      footnotes: footnotes ?? this.footnotes,
      createdBy: createdBy,
      createdAt: createdAt,
      updatedAt: updatedAt,
      publishedAt: publishedAt,
    );
  }

  // ---- grid editing helpers (each returns a new Timetable) -------------

  // ---- Firestore -------------------------------------------------------

  factory Timetable.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Timetable.fromMap(doc.id, doc.data()!);

  factory Timetable.fromMap(String id, Map<String, dynamic> data) {
    final rows = ((data['rows'] as num?)?.toInt() ?? 1).clamp(1, maxRows);
    final cols = ((data['cols'] as num?)?.toInt() ?? 1).clamp(1, maxCols);

    // Column widths: pad or trim so the list always matches `cols`.
    final rawWidths = (data['colWidths'] as List?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        <int>[];
    final widths = List<int>.generate(
      cols,
      (i) => (i < rawWidths.length ? rawWidths[i] : defaultColWidth)
          .clamp(minColWidth, maxColWidth),
    );

    final cells = <String, TimetableCell>{};
    final rawCells = data['cells'] as Map<String, dynamic>? ?? {};
    rawCells.forEach((k, v) {
      final m = _keyPattern.firstMatch(k);
      if (m == null || v is! Map<String, dynamic>) return;
      final r = int.parse(m.group(1)!);
      final c = int.parse(m.group(2)!);
      if (r < rows && c < cols) cells[k] = TimetableCell.fromMap(v);
    });

    return Timetable(
      id: id,
      title: (data['title'] as String?) ?? '',
      subtitle: (data['subtitle'] as String?) ?? '',
      academicYear: (data['academicYear'] as String?) ?? '',
      programType: (data['programType'] as String?) ?? '',
      year: (data['year'] as num?)?.toInt() ?? 0,
      semester: (data['semester'] as num?)?.toInt() ?? 0,
      type: TimetableType.fromValue(data['type'] as String?),
      audience: TimetableAudience.fromValue(data['audience'] as String?),
      status: data['status'] == 'published'
          ? TimetableStatus.published
          : TimetableStatus.draft,
      rows: rows,
      cols: cols,
      colWidths: widths,
      cells: cells,
      footnotes:
          (data['footnotes'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
      createdBy: (data['createdBy'] as String?) ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      publishedAt: (data['publishedAt'] as Timestamp?)?.toDate(),
    );
  }
}
