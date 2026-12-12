import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/timetable.dart';

part 'timetable_grid_views.dart';

/// Inclusive selection, normalised top-left first.
class CellRange {
  final int r1;
  final int c1;
  final int r2;
  final int c2;

  const CellRange(this.r1, this.c1, this.r2, this.c2);

  factory CellRange.between(int ar, int ac, int fr, int fc) => CellRange(
        ar < fr ? ar : fr,
        ac < fc ? ac : fc,
        ar < fr ? fr : ar,
        ac < fc ? fc : ac,
      );

  bool contains(int r, int c) => r >= r1 && r <= r2 && c >= c1 && c <= c2;
  int get rowCount => r2 - r1 + 1;
  int get colCount => c2 - c1 + 1;
  bool get isSingle => r1 == r2 && c1 == c2;
}

/// "A", "B", ... "T": spreadsheet-style column letter.
String columnLabel(int col) => String.fromCharCode(65 + col);

/// "A1" or "A1:C3".
String rangeLabel(CellRange range) {
  final first = '${columnLabel(range.c1)}${range.r1 + 1}';
  if (range.isSingle) return first;
  return '$first:${columnLabel(range.c2)}${range.r2 + 1}';
}

/// Scrollable grid; paper colours in both themes.
class TimetableGrid extends StatelessWidget {
  static const double rowHeaderWidth = 40;
  static const double colHeaderHeight = 28;

  final Timetable timetable;
  final bool editable;
  final CellRange? selection;
  final void Function(int row, int col)? onCellTap;
  final void Function(int row, int col)? onCellDoubleTap;
  final void Function(int row)? onRowHeaderTap;
  final void Function(int col)? onColHeaderTap;

  const TimetableGrid({
    super.key,
    required this.timetable,
    this.editable = false,
    this.selection,
    this.onCellTap,
    this.onCellDoubleTap,
    this.onRowHeaderTap,
    this.onColHeaderTap,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (editable) _columnHeaders(),
              for (var r = 0; r < timetable.rows; r++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (editable) _rowHeader(r),
                      for (var c = 0; c < timetable.cols; c++) _box(r, c),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerBox({
    required String text,
    required double width,
    required double height,
    required bool highlighted,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: highlighted ? const Color(0xFFCFE0E6) : const Color(0xFFEDEDED),
          border: Border.all(color: Colors.black26, width: 0.5),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.black54,
          ),
        ),
      ),
    );
  }

  Widget _columnHeaders() {
    return Row(
      children: [
        SizedBox(width: rowHeaderWidth, height: colHeaderHeight),
        for (var c = 0; c < timetable.cols; c++)
          _headerBox(
            text: columnLabel(c),
            width: timetable.colWidths[c].toDouble(),
            height: colHeaderHeight,
            highlighted:
                selection != null && c >= selection!.c1 && c <= selection!.c2,
            onTap: onColHeaderTap == null ? null : () => onColHeaderTap!(c),
          ),
      ],
    );
  }

  Widget _rowHeader(int r) {
    return _headerBox(
      text: '${r + 1}',
      width: rowHeaderWidth,
      height: 44,
      highlighted:
          selection != null && r >= selection!.r1 && r <= selection!.r2,
      onTap: onRowHeaderTap == null ? null : () => onRowHeaderTap!(r),
    );
  }
}
