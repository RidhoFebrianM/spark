import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/jakarta_time.dart';
import '../bookings/domain/booking.dart';

const pdfNavy = PdfColor.fromInt(0xFF0D4A73);
const pdfLine = PdfColor.fromInt(0xFF9AA5B1);

// shortcut: built-in Helvetica covers Latin-1 only; phone keyboards' curly quotes/dashes are mapped to ASCII and
// any other character (e.g. CJK) prints as "?". Embed a Unicode TTF if such names become common.
String pdfSafe(String v) => v
    .replaceAll(RegExp('[\u2018\u2019\u201A\u2032]'), "'")
    .replaceAll(RegExp('[\u201C\u201D\u201E\u2033]'), '"')
    .replaceAll(RegExp('[\u2013\u2014\u2212]'), '-')
    .replaceAll('\u2026', '...')
    .replaceAll(RegExp('[^\u0000-\u00FF]'), '?');

/// PLN Indonesia Power letterhead: logo left, unit name right, double rule below.
pw.Widget pdfLetterhead(Uint8List logo) => pw.Column(
  children: [
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Image(pw.MemoryImage(logo), height: 34),
        pw.SizedBox(width: 16),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'PT PLN INDONESIA POWER',
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: pdfNavy),
              ),
              pw.Text('UNIT BISNIS PEMBANGKITAN KEPRI', style: pw.TextStyle(fontSize: 10, color: pdfNavy)),
            ],
          ),
        ),
      ],
    ),
    pw.SizedBox(height: 6),
    pw.Container(height: 2, color: pdfNavy),
    pw.SizedBox(height: 1.5),
    pw.Container(height: 0.6, color: pdfNavy),
    pw.SizedBox(height: 14),
  ],
);

/// "Dicetak dari SPARK pada …" left, page x of y right.
pw.Widget pdfFooter(pw.Context context, String printed) {
  const small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text('Dicetak dari SPARK pada $printed WIB', style: small),
      pw.Text('Halaman ${context.pageNumber} dari ${context.pagesCount}', style: small),
    ],
  );
}

/// Printable "Daftar Hadir Rapat" on A4 with the PLN Indonesia Power letterhead.
Future<Uint8List> buildAttendancePdf(BookingDetail d, {required Uint8List logo, DateTime? printedAt}) {
  final b = d.booking;
  final start = utcToJakarta(b.startAt);
  final day = DateFormat('EEEE, d MMMM y', 'id').format(start);
  final printed = DateFormat('d MMMM y HH:mm', 'id').format(utcToJakarta(printedAt ?? DateTime.now()));
  final signer = b.responsiblePerson?.trim().isNotEmpty == true ? b.responsiblePerson! : (b.organizerName ?? '-');
  const small = pw.TextStyle(fontSize: 9);

  final doc = pw.Document(title: 'Daftar Hadir ${b.code}', author: 'SPARK');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 32, 40, 36),
      header: (context) => pdfLetterhead(logo),
      footer: (context) => pdfFooter(context, printed),
      build: (context) => [
        pw.Center(
          child: pw.Text(
            'DAFTAR HADIR RAPAT',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, letterSpacing: 1),
          ),
        ),
        pw.SizedBox(height: 14),
        pw.Table(
          columnWidths: const {0: pw.FixedColumnWidth(110), 1: pw.FixedColumnWidth(10), 2: pw.FlexColumnWidth()},
          children: [
            for (final (label, value) in [
              ('Acara', pdfSafe(b.title)),
              ('Hari / tanggal', day),
              ('Waktu', '${fmtTime(b.startAt)} - ${fmtTime(b.endAt)} WIB'),
              ('Tempat', pdfSafe(b.roomName)),
              ('Penyelenggara', pdfSafe(b.organizerName ?? '-')),
              ('No. pemesanan', b.code),
            ])
              pw.TableRow(
                children: [
                  pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(label)),
                  pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(':')),
                  pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(value)),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.TableHelper.fromTextArray(
          headers: const ['No', 'Nama', 'Jabatan', 'Perusahaan / Instansi', 'Waktu hadir'],
          data: [
            for (final (i, a) in d.attendees.indexed)
              [
                '${i + 1}',
                pdfSafe(a.name),
                pdfSafe(a.position),
                pdfSafe(a.company),
                a.checkedInAt == null ? '-' : '${fmtTime(a.checkedInAt!)} WIB',
              ],
          ],
          border: pw.TableBorder.all(color: pdfLine, width: 0.6),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
          headerDecoration: const pw.BoxDecoration(color: pdfNavy),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          columnWidths: const {
            0: pw.FixedColumnWidth(28),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(2.4),
            3: pw.FlexColumnWidth(2.8),
            4: pw.FixedColumnWidth(64),
          },
          cellAlignments: const {0: pw.Alignment.center, 4: pw.Alignment.center},
        ),
        if (d.attendees.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Text('Belum ada peserta yang mengisi kehadiran.', style: small),
          ),
        pw.SizedBox(height: 6),
        pw.Text('Jumlah hadir: ${d.attendees.length} orang', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 28),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 200,
            child: pw.Column(
              children: [
                pw.Text('Tanjungpinang, ${DateFormat('d MMMM y', 'id').format(start)}'),
                pw.Text('Penanggung jawab rapat'),
                pw.SizedBox(height: 56),
                pw.Text(pdfSafe(signer), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Container(height: 0.6, color: PdfColors.black),
              ],
            ),
          ),
        ),
      ],
    ),
  );
  return doc.save();
}
