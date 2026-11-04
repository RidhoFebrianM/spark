import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/reports/usage_report_page.dart';

Booking _b(String user, String name, String start, int minutes, {String title = 'Rapat', String room = 'Ruang A'}) {
  final s = DateTime.parse(start);
  return Booking.fromJson({
    'id': '$user$start',
    'booking_code': 'BK-$user',
    'title': title,
    'organizer_id': user,
    'organizer': {'full_name': name},
    'room_id': room,
    'room': {'name': room},
    'start_at': s.toIso8601String(),
    'end_at': s.add(Duration(minutes: minutes)).toIso8601String(),
    'participant_count': 5,
    'participant_type': 'internal',
    'meeting_mode': 'offline',
    'status': 'confirmed',
  });
}

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  test('summarizeUsage groups per user, most meetings first', () {
    final users = summarizeUsage([
      _b('u1', 'Ani', '2026-10-01T02:00:00Z', 60),
      _b('u2', 'Budi', '2026-10-01T03:00:00Z', 30),
      _b('u2', 'Budi', '2026-10-02T03:00:00Z', 90, room: 'Ruang B'),
    ]);
    expect(users.map((u) => u.name), ['Budi', 'Ani']);
    expect(users.first.total, const Duration(minutes: 120));
    expect(users.first.rooms, {'Ruang A', 'Ruang B'});
    expect(fmtDuration(users.first.total), '2 j');
    expect(fmtDuration(const Duration(minutes: 90)), '1 j 30 m');
    expect(fmtDuration(Duration.zero), '0 m');
  });

  test('usageCsv uses WIB times and quotes risky cells', () {
    final csv = usageCsv([_b('u1', 'Ani', '2026-10-01T17:30:00Z', 45, title: 'Rapat "A", final')]).split('\r\n');
    expect(csv, hasLength(2));
    expect(csv[1], 'Ani,BK-u1,2026-10-02,00:30,01:15,45,Ruang A,"Rapat ""A"", final",5,Terkonfirmasi');
  });

  test('usageCsv neutralises spreadsheet formulas', () {
    final row = usageCsv([_b('u1', '=HYPERLINK("x")', '2026-10-01T02:00:00Z', 30, title: '+cmd')]).split('\r\n')[1];
    expect(row, startsWith('"\'=HYPERLINK(""x"")",'));
    expect(row, contains(",'+cmd,"));
  });
}
