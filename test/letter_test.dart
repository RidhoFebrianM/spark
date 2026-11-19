import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/letters/letter_pdf.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  test('letter PDF builds with members, skipped empty rows and unicode text', () async {
    final logo = File('assets/images/logo_pln_ip.png').readAsBytesSync();
    final pdf = await buildLetterPdf(
      logo: logo,
      title: 'SURAT TUGAS PERJALANAN DINAS',
      code: 'DNS-20261119-001',
      intro: 'Menugaskan pegawai berikut:',
      rows: [('Tujuan', 'Tanjung Pinang – Batam'), ('Catatan', null)],
      members: [
        ['Budi “Santoso”', 'Supervisor'],
        ['Ani', '-'],
      ],
      requester: 'Budi Santoso',
      approver: 'Admin',
      approvedAt: DateTime.utc(2026, 11, 19, 2),
      printedAt: DateTime.utc(2026, 11, 19, 3),
    );
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    final out = Platform.environment['LETTER_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(pdf);
  });
}
