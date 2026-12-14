import 'dart:convert';
import 'dart:typed_data';
import '../../data/models/result_document.dart';

part 'application_pdf.dart';
part 'result_pdf_assemble.dart';

const _left = 50;
const _bottom = 60;
const _top = 800;

/// The badge's side on the page, and where the text beside it starts.
const _logoSide = 80;
const _besideLogo = _left + _logoSide + 12;
const _photoSide = 80;

/// Table columns: where each starts and how many characters fit at size 10.
const _columns = [(50, 48), (330, 9), (400, 7), (455, 5), (500, 7)];
const _headings = ['Course unit', 'Course /40', 'UHPAB', 'Grade', 'Points'];

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

/// Wraps [value] to [width], at spaces if possible.
List<String> wrapText(String value, int width) {
  final lines = <String>[];
  var rest = value.trim();
  while (rest.length > width) {
    final space = rest.lastIndexOf(' ', width);
    final cut = space > 0 ? space : width;
    lines.add(rest.substring(0, cut).trimRight());
    rest = rest.substring(cut).trimLeft();
  }
  if (rest.isNotEmpty) lines.add(rest);
  return lines;
}

/// The width and height in pixels of a JPEG, or null if [bytes] is not one.
(int, int)? jpegSize(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
  var i = 2;
  // Segment: FF, kind, length. Frame header (C0-C2) holds size.
  while (i + 9 <= bytes.length && bytes[i] == 0xFF) {
    final kind = bytes[i + 1];
    if (kind >= 0xC0 && kind <= 0xC2) {
      return (
        bytes[i + 7] << 8 | bytes[i + 8],
        bytes[i + 5] << 8 | bytes[i + 6],
      );
    }
    i += 2 + (bytes[i + 2] << 8 | bytes[i + 3]);
  }
  return null;
}

/// One printed signature: who signed, in what position, and when.
typedef PrintedSignature = ({String name, String position, DateTime? date});

/// A4 result slip or transcript, multi-page; [logo] is a colour JPEG. With
/// [signatures] (a document kept for signing) the page shows only the people
/// who signed, in place of the two signature lines to sign by hand; [marks]
/// are printed under them (prepared by, verified by).
Uint8List resultPdf(
  ResultDocument document, {
  Uint8List? logo,
  Uint8List? photo,
  List<PrintedSignature>? signatures,
  List<String> marks = const [],
}) {
  final size = logo == null ? null : jpegSize(logo);
  final photoSize = photo == null ? null : jpegSize(photo);
  // Where heading text must stop, left of the photo.
  var right = photoSize == null ? 545 : 545 - _photoSide - 10;
  final pages = <StringBuffer>[StringBuffer()];
  var y = _top;

  void newPage() {
    pages.add(StringBuffer());
    y = _top;
  }

  /// Starts a new page unless [height] points are left on this one.
  void need(int height) {
    if (y - height < _bottom) newPage();
  }

  void put(String value, int x, int size, bool bold) {
    pages.last.writeln('BT /${bold ? 'F2' : 'F1'} $size Tf $x $y Td '
        '(${_pdfText(value)}) Tj ET');
  }

  void rule() {
    pages.last.writeln('0.5 w $_left ${y + 4} m 545 ${y + 4} l S');
  }

  void text(String value, {int size = 10, bool bold = false, int x = _left}) {
    // Helvetica averages a little over half its size per character.
    for (final line in wrapText(value, (right - x) * 20 ~/ (11 * size))) {
      need(size + 5);
      put(line, x, size, bold);
      y -= size + 5;
    }
  }

  void row(List<String> cells, {bool bold = false}) {
    final wrapped = [
      for (var i = 0; i < _columns.length; i++)
        wrapText(cells[i], _columns[i].$2),
    ];
    final height =
        wrapped.fold<int>(1, (most, c) => c.length > most ? c.length : most);
    need(height * 13);
    final start = y;
    for (var i = 0; i < _columns.length; i++) {
      y = start;
      for (final line in wrapped[i]) {
        put(line, _columns[i].$1, 10, bold);
        y -= 13;
      }
    }
    y = start - height * 13;
  }

  final wording = document.wording;
  final headingX = size == null ? _left : _besideLogo;
  if (size != null) {
    pages.last.writeln('q $_logoSide 0 0 $_logoSide $_left '
        '${_top + 14 - _logoSide} cm /Logo Do Q');
  }
  if (photoSize != null) {
    pages.last.writeln('q $_photoSide 0 0 $_photoSide ${545 - _photoSide} '
        '${_top + 14 - _photoSide} cm /Photo Do Q');
  }
  text(wording['schoolName'] ?? '', size: 18, bold: true, x: headingX);
  text(wording['motto'] ?? '', bold: true, x: headingX);
  for (final key in ['address', 'contact', 'accreditation']) {
    text(wording[key] ?? '', x: headingX);
  }
  // The line under the heading must clear the badge.
  if (size != null && y > _top - _logoSide) y = _top - _logoSide;
  if (photoSize != null && y > _top - _photoSide) y = _top - _photoSide;
  right = 545;
  y -= 10;
  rule();
  y -= 14;
  text(document.title, size: 14, bold: true);
  y -= 6;
  for (final detail in document.details) {
    if (detail.value.trim().isNotEmpty) {
      text('${detail.label}: ${detail.value}', size: 11);
    }
  }

  for (final section in document.sections) {
    // Keeps a heading with its first lines.
    need(80);
    y -= 12;
    text(section.heading, size: 12, bold: true);
    y -= 2;
    row(_headings, bold: true);
    rule();
    y -= 3;
    for (final r in section.rows) {
      // A long table repeats its headings on the next page.
      if (y - 39 < _bottom) {
        newPage();
        row(_headings, bold: true);
        rule();
        y -= 3;
      }
      row([r.unit, r.coursework, r.uhpab, r.grade, r.points]);
    }
    if (section.summary.trim().isNotEmpty) text(section.summary, bold: true);
  }

  need(130);
  y -= 30;
  if (signatures == null) {
    for (final key in ['signatory1', 'signatory2']) {
      final who = wording[key]?.trim() ?? '';
      if (who.isEmpty) continue;
      text('$who: ______________________   Date: ____________', size: 11);
      y -= 22;
    }
  } else {
    for (final s in signatures) {
      final date = s.date;
      text('Signed by: ${s.name}', size: 11, bold: true);
      text('Position: ${s.position}', size: 11);
      if (date != null) {
        text('Date signed: ${date.day} ${_months[date.month - 1]} ${date.year}',
            size: 11);
      }
      y -= 14;
    }
    // Who prepared it and, once verified, the boss's mark.
    for (final mark in marks) {
      text(mark, size: 10);
    }
    if (marks.isNotEmpty) y -= 10;
  }
  text(wording['footer'] ?? '', size: 9);

  for (var i = 0; i < pages.length; i++) {
    y = 30;
    pages[i].writeln('BT /F1 8 Tf 500 $y Td '
        '(Page ${i + 1} of ${pages.length}) Tj ET');
  }
  return _assemble(
    [for (final page in pages) page.toString()],
    {
      if (size != null) 'Logo': (logo!, size),
      if (photoSize != null) 'Photo': (photo!, photoSize),
    },
  );
}
