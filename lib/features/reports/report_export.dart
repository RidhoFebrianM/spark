import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/jakarta_time.dart';
import '../attendance/attendance_pdf.dart';

/// One table of a report: a PDF section and an Excel sheet.
class ReportTable {
  const ReportTable(this.name, this.headers, this.rows, {required this.widths, this.center = const {}});

  /// Section title in the PDF, sheet name in Excel (max 31 chars).
  final String name;
  final List<String> headers;
  final List<List<String>> rows;

  /// Column widths in Excel characters; also the relative widths in the PDF.
  final List<double> widths;

  /// Columns centred (numbers, codes, times).
  final Set<int> center;
}

class Report {
  const Report({required this.title, required this.period, required this.summary, required this.tables});

  final String title;
  final String period;
  final List<(String, String)> summary;
  final List<ReportTable> tables;
}

String _printed(DateTime? at) => DateFormat('d MMMM y HH:mm', 'id').format(utcToJakarta(at ?? DateTime.now()));

/// A4 landscape with the PLN IP letterhead: title, period, summary boxes, then each table (header repeats per page).
Future<Uint8List> buildReportPdf(Report r, {required Uint8List logo, DateTime? printedAt}) {
  final printed = _printed(printedAt);
  final doc = pw.Document(title: r.title, author: 'SPARK');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
      header: (context) => pdfLetterhead(logo),
      footer: (context) => pdfFooter(context, printed),
      build: (context) => [
        pw.Center(
          child: pw.Text(
            r.title.toUpperCase(),
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, letterSpacing: 1),
          ),
        ),
        pw.SizedBox(height: 3),
        pw.Center(child: pw.Text('Periode ${pdfSafe(r.period)}', style: const pw.TextStyle(fontSize: 10))),
        pw.SizedBox(height: 12),
        pw.Row(
          children: [
            for (final (label, value) in r.summary)
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.symmetric(horizontal: 3),
                  padding: const pw.EdgeInsets.symmetric(vertical: 7),
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: pdfLine, width: 0.6)),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        pdfSafe(value),
                        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: pdfNavy),
                      ),
                      pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        for (final t in r.tables) ...[
          pw.SizedBox(height: 14),
          pw.Text(
            t.name,
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: pdfNavy),
          ),
          pw.SizedBox(height: 5),
          pw.TableHelper.fromTextArray(
            headers: t.headers,
            data: [
              for (final row in t.rows) [for (final c in row) pdfSafe(c)],
            ],
            border: pw.TableBorder.all(color: pdfLine, width: 0.5),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: pdfNavy),
            headerAlignment: pw.Alignment.center,
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF2F5F8)),
            columnWidths: {for (final (i, w) in t.widths.indexed) i: pw.FlexColumnWidth(w)},
            cellAlignment: pw.Alignment.centerLeft,
            cellAlignments: {for (final i in t.center) i: pw.Alignment.center},
          ),
        ],
      ],
    ),
  );
  return doc.save();
}

// ------------------------------------------------------------------ xlsx

String _x(String v) => v
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Control characters (except tab/newline) make Excel reject the file.
    .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '');

/// 0 → A, 25 → Z, 26 → AA.
String _col(int i) => i < 26 ? String.fromCharCode(65 + i) : _col(i ~/ 26 - 1) + _col(i % 26);

// Style ids in _styles' cellXfs.
const _sTitle = 1, _sHeader = 2, _sCell = 3, _sCellCenter = 4, _sLabel = 5, _sNumber = 6;

const _styles = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<fonts count="4">
<font><sz val="10"/><name val="Calibri"/></font>
<font><b/><sz val="14"/><color rgb="FF0D4A73"/><name val="Calibri"/></font>
<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
<font><b/><sz val="10"/><name val="Calibri"/></font>
</fonts>
<fills count="3">
<fill><patternFill patternType="none"/></fill>
<fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF0D4A73"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="2">
<border><left/><right/><top/><bottom/><diagonal/></border>
<border><left style="thin"><color rgb="FF9AA5B1"/></left><right style="thin"><color rgb="FF9AA5B1"/></right><top style="thin"><color rgb="FF9AA5B1"/></top><bottom style="thin"><color rgb="FF9AA5B1"/></bottom><diagonal/></border>
</borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="7">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="top" wrapText="1"/></xf>
<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="top"/></xf>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''';

String _sheetXml(Report r, ReportTable t, {required bool withSummary}) {
  final rows = <String>[];
  final merges = <String>[];
  final last = _col(t.headers.length - 1);
  String cell(int row, int col, String v, int style) {
    final ref = '${_col(col)}$row';
    // Whole numbers become real numbers so Excel can sum them.
    if (style == _sNumber && RegExp(r'^\d{1,9}$').hasMatch(v)) return '<c r="$ref" s="$style"><v>$v</v></c>';
    return '<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${_x(v)}</t></is></c>';
  }

  void add(List<String> cells, {double? height}) {
    final n = rows.length + 1;
    final ht = height == null ? '' : ' ht="$height" customHeight="1"';
    rows.add('<row r="$n"$ht>${cells.join()}</row>');
  }

  add([cell(1, 0, r.title.toUpperCase(), _sTitle)], height: 22);
  merges.add('A1:${last}1');
  add([cell(2, 0, 'Periode ${r.period}', 0)]);
  merges.add('A2:${last}2');
  add([]);
  if (withSummary) {
    for (final (label, value) in r.summary) {
      final n = rows.length + 1;
      add([cell(n, 0, label, _sLabel), cell(n, 2, value, 0)]);
      merges.add('A$n:B$n');
    }
    add([]);
  }
  final headerRow = rows.length + 1;
  add([for (final (i, h) in t.headers.indexed) cell(headerRow, i, h, _sHeader)], height: 30);
  for (final row in t.rows) {
    final n = rows.length + 1;
    add([
      for (final (i, v) in row.indexed)
        cell(n, i, v, t.center.contains(i) ? (RegExp(r'^\d+$').hasMatch(v) ? _sNumber : _sCellCenter) : _sCell),
    ]);
  }

  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>'
      '<sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="$headerRow" topLeftCell="A${headerRow + 1}" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>'
      '<cols>${[for (final (i, w) in t.widths.indexed) '<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>'].join()}</cols>'
      '<sheetData>${rows.join()}</sheetData>'
      '<mergeCells count="${merges.length}">${merges.map((m) => '<mergeCell ref="$m"/>').join()}</mergeCells>'
      '<pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/>'
      '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/>'
      '</worksheet>';
}

/// A real .xlsx (Office Open XML): one sheet per table, styled header, frozen header row, landscape print.
Uint8List buildReportXlsx(Report r) {
  final names = [
    for (final t in r.tables)
      t.name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').substring(0, t.name.length > 31 ? 31 : t.name.length),
  ];
  final sheets = [for (final (i, _) in r.tables.indexed) i + 1];
  final a = Archive()
    ..addFile(
      ArchiveFile.string(
        '[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            '${sheets.map((n) => '<Override PartName="/xl/worksheets/sheet$n.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>').join()}'
            '</Types>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        '_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
            '${sheets.map((n) => '<sheet name="${_x(names[n - 1])}" sheetId="$n" r:id="rId$n"/>').join()}'
            '</sheets></workbook>',
      ),
    )
    ..addFile(
      ArchiveFile.string(
        'xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${sheets.map((n) => '<Relationship Id="rId$n" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$n.xml"/>').join()}'
            '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
            '</Relationships>',
      ),
    )
    ..addFile(ArchiveFile.string('xl/styles.xml', _styles));
  for (final (i, t) in r.tables.indexed) {
    a.addFile(ArchiveFile.string('xl/worksheets/sheet${i + 1}.xml', _sheetXml(r, t, withSummary: i == 0)));
  }
  return ZipEncoder().encodeBytes(a);
}

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
