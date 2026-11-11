import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/attendance/attendance_pdf.dart';
import 'package:spark/features/bookings/domain/booking.dart';

BookingDetail _detail(List<Map<String, dynamic>> attendees) => BookingDetail.fromJson({
  'id': 'b1',
  'booking_code': 'SPK-20261025-00001',
  'title': 'Rapat vendor',
  'organizer_id': 'u1',
  'organizer': {'full_name': 'Ani'},
  'responsible_person': 'Budi',
  'room_id': 'r1',
  'room': {'name': 'R. PLTD'},
  'start_at': '2026-10-27T02:00:00Z', // 09:00 WIB
  'end_at': '2026-10-27T03:00:00Z',
  'participant_count': 5,
  'participant_type': 'mixed',
  'meeting_mode': 'offline',
  'status': 'confirmed',
  'attendance_token': 'abc123',
  'booking_attendees': attendees,
});

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  test('attendance window opens 15 minutes before the start and closes 24 hours after, attendees in arrival order', () {
    final d = _detail([
      {
        'participant_name': 'Rina',
        'position': 'Manajer',
        'company': 'PT Mitra',
        'checked_in_at': '2026-10-27T02:05:00Z',
      },
      {'participant_name': 'Budi', 'position': 'Staf', 'company': 'PLN IP', 'checked_in_at': '2026-10-27T01:50:00Z'},
    ]);
    expect(d.booking.attendanceToken, 'abc123');
    expect(d.booking.attendanceOpensAt, DateTime.utc(2026, 10, 27, 1, 45));
    expect(d.booking.attendanceClosesAt, DateTime.utc(2026, 10, 28, 2));
    expect(d.attendees.map((a) => a.name), ['Budi', 'Rina']);
  });

  test('attendance PDF is a valid document with the list', () async {
    final logo = File('assets/images/logo_pln_ip.png').readAsBytesSync();
    final d = _detail([
      {
        'participant_name': 'Rina',
        'position': 'Manajer',
        'company': 'PT Mitra',
        'checked_in_at': '2026-10-27T02:05:00Z',
      },
    ]);
    final pdf = await buildAttendancePdf(d, logo: logo, printedAt: DateTime.utc(2026, 10, 27, 3));
    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(pdf.length, greaterThan(2000));
    // Phone keyboards insert curly quotes; names may carry accents or non-Latin letters.
    final unicode = await buildAttendancePdf(
      _detail([
        {'participant_name': 'Zoë D’Souza', 'position': 'Kepala — Divisi', 'company': '株式会社 Ñandú'},
      ]),
      logo: logo,
    );
    expect(latin1.decode(unicode.sublist(0, 5)), '%PDF-');
    final empty = await buildAttendancePdf(_detail([]), logo: logo);
    expect(latin1.decode(empty.sublist(0, 5)), '%PDF-');
  });

  test('pdfSafe maps phone punctuation to printable text', () {
    expect(pdfSafe('Ma’ruf “Bos” — Zoë…'), 'Ma\'ruf "Bos" - Zoë...');
    expect(pdfSafe('株式会社 A'), '???? A');
  });
}
