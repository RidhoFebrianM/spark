import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/reports/report_export.dart';
import 'package:spark/features/reports/usage_report_page.dart';

Booking _b(String user, String start, {List<Map<String, dynamic>> catering = const []}) => Booking.fromJson({
  'id': '$user$start',
  'booking_code': 'BK-$user',
  'title': 'Rapat <evaluasi> & "kinerja"',
  'organizer_id': user,
  'organizer': {'full_name': user},
  'room_id': 'r1',
  'room': {'name': 'Ruang Melati'},
  'start_at': start,
  'end_at': DateTime.parse(start).add(const Duration(hours: 2)).toIso8601String(),
  'participant_count': 12,
  'participant_type': 'internal',
  'meeting_mode': 'offline',
  'status': 'confirmed',
  'booking_catering': catering,
});

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  late final report = usageReport([
    _b(
      'Ani',
      '2026-11-03T02:00:00Z',
      catering: [
        for (final (seq, at) in [(1, '2026-11-03T02:30:00Z'), (2, '2026-11-03T03:30:00Z')])
          {
            'id': 'c$seq',
            'sequence': seq,
            'catering_type': 'snack',
            'quantity': 12,
            'serving_at': at,
            'status': 'pending',
          },
      ],
    ),
    _b('Budi', '2026-11-04T06:00:00Z'),
  ], '1 Nov 2026 – 30 Nov 2026');

  test('usageReport carries snack 1 / snack 2 into the detail table', () {
    final detail = report.tables[1];
    expect(detail.rows.first.sublist(8, 10), ['×12 (09:30)', '×12 (10:30)']);
    expect(detail.rows.last.sublist(8, 10), ['-', '-']);
    expect(report.summary.sublist(3), [
      ('Rapat dengan konsumsi', '1'),
      ('Paket snack', '24'),
      ('Paket makan siang', '0'),
    ]);
  });

  test('buildReportXlsx is a zip with escaped cells, numbers and one sheet per table', () {
    final bytes = buildReportXlsx(report);
    final zip = ZipDecoder().decodeBytes(bytes);
    String file(String name) => utf8.decode(zip.findFile(name)!.content as List<int>);
    expect(file('xl/workbook.xml'), contains('<sheet name="Rincian pemesanan" sheetId="2" r:id="rId2"/>'));
    final sheet = file('xl/worksheets/sheet2.xml');
    expect(sheet, contains('Rapat &lt;evaluasi&gt; &amp; &quot;kinerja&quot;'));
    expect(sheet, contains('×12 (10:30)'));
    expect(sheet, matches(RegExp(r'<c r="H\d+" s="6"><v>12</v></c>'))); // participants as a number
    final dir = Platform.environment['REPORT_OUT'];
    if (dir != null) File('$dir/laporan.xlsx').writeAsBytesSync(bytes);
  });

  test('buildReportPdf renders', () async {
    final logo = File('assets/images/logo_pln_ip.png').readAsBytesSync();
    final pdf = await buildReportPdf(report, logo: logo, printedAt: DateTime.utc(2026, 11, 12, 3));
    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    final dir = Platform.environment['REPORT_OUT'];
    if (dir != null) File('$dir/laporan.pdf').writeAsBytesSync(pdf);
  });
}
