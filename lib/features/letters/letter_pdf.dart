import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/download/download.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../attendance/attendance_pdf.dart' show pdfFooter, pdfLetterhead, pdfLine, pdfNavy, pdfSafe;

/// Approved-request letter (surat jalan / surat tugas / bukti pemesanan) on A4 with the PLN letterhead.
Future<Uint8List> buildLetterPdf({
  required Uint8List logo,
  required String title,
  required String code,
  required String intro,
  required List<(String, String?)> rows, // rows with a null value are left out
  List<List<String>> members = const [],
  required String requester,
  String? approver,
  DateTime? approvedAt,
  DateTime? printedAt,
}) {
  final now = printedAt ?? DateTime.now();
  final printed = DateFormat('d MMMM y HH:mm', 'id').format(utcToJakarta(now));
  pw.Widget cell(String t) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(t));
  pw.Widget sign(String role, String name, {String? note}) => pw.SizedBox(
    width: 200,
    child: pw.Column(
      children: [
        pw.Text(role),
        pw.SizedBox(height: 56),
        pw.Text(pdfSafe(name), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.Container(height: 0.6, color: PdfColors.black),
        if (note != null) pw.Text(note, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ),
  );

  final doc = pw.Document(title: '$title $code', author: 'SPARK');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 32, 40, 36),
      header: (context) => pdfLetterhead(logo),
      footer: (context) => pdfFooter(context, printed),
      build: (context) => [
        pw.Center(
          child: pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 15,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1,
              decoration: pw.TextDecoration.underline,
            ),
          ),
        ),
        pw.Center(child: pw.Text('Nomor: $code')),
        pw.SizedBox(height: 18),
        pw.Text(pdfSafe(intro)),
        pw.SizedBox(height: 10),
        pw.Table(
          columnWidths: const {0: pw.FixedColumnWidth(120), 1: pw.FixedColumnWidth(10), 2: pw.FlexColumnWidth()},
          children: [
            for (final (label, value) in rows)
              if (value != null) pw.TableRow(children: [cell(label), cell(':'), cell(pdfSafe(value))]),
          ],
        ),
        if (members.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['No', 'Nama', 'Jabatan'],
            data: [
              for (final (i, m) in members.indexed) ['${i + 1}', for (final v in m) pdfSafe(v)],
            ],
            border: pw.TableBorder.all(color: pdfLine, width: 0.6),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: pdfNavy),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            columnWidths: const {0: pw.FixedColumnWidth(28), 1: pw.FlexColumnWidth(3), 2: pw.FlexColumnWidth(2.5)},
            cellAlignments: const {0: pw.Alignment.center},
          ),
        ],
        pw.SizedBox(height: 12),
        pw.Text('Demikian surat ini dibuat untuk dipergunakan sebagaimana mestinya.'),
        pw.SizedBox(height: 24),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Tanjungpinang, ${DateFormat('d MMMM y', 'id').format(utcToJakarta(approvedAt ?? now))}'),
        ),
        pw.SizedBox(height: 4),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            sign('Pemohon,', requester),
            sign(
              'Menyetujui,',
              approver ?? '-',
              note: approvedAt == null
                  ? null
                  : 'Disetujui di SPARK ${DateFormat('d MMM y HH:mm', 'id').format(utcToJakarta(approvedAt))} WIB',
            ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}

/// Loads the logo, builds the letter and saves it; web only.
Future<void> downloadLetter(
  BuildContext context,
  String fileName,
  Future<Uint8List> Function(Uint8List logo) build,
) async {
  final logo = (await rootBundle.load('assets/images/logo_pln_ip.png')).buffer.asUint8List();
  final pdf = await build(logo);
  final ok = downloadBytes(fileName, pdf, 'application/pdf');
  if (!ok && context.mounted) showSnack(context, 'Unduh PDF hanya tersedia di versi web.');
}

/// "Unduh surat" button shown on approved requests.
class LetterButton extends StatelessWidget {
  const LetterButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: const Text('Unduh surat (PDF)'),
    ),
  );
}
