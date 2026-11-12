import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/reports/usage_report_page.dart';

Booking _b(
  String user,
  String name,
  String start,
  int minutes, {
  String title = 'Rapat',
  String room = 'Ruang A',
  List<Map<String, dynamic>> catering = const [],
}) {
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
    'booking_catering': catering,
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
    expect(csv[1], 'Ani,BK-u1,2026-10-02,00:30,01:15,45,Ruang A,"Rapat ""A"", final",5,Terkonfirmasi,,,');
  });

  test('usageCsv neutralises spreadsheet formulas', () {
    final row = usageCsv([_b('u1', '=HYPERLINK("x")', '2026-10-01T02:00:00Z', 30, title: '+cmd')]).split('\r\n')[1];
    expect(row, startsWith('"\'=HYPERLINK(""x"")",'));
    expect(row, contains(",'+cmd,"));
  });

  Map<String, dynamic> c(int seq, String at, {String status = 'pending', String type = 'snack'}) => {
    'id': 'c$seq',
    'sequence': seq,
    'catering_type': type,
    'quantity': 20,
    'serving_at': at,
    'status': status,
  };

  test('lunch gets its own column; snack & lunch fills both', () {
    final lunch = _b('u1', 'Ani', '2026-10-01T02:00:00Z', 240, catering: [c(1, '2026-10-01T05:00:00Z', type: 'lunch')]);
    expect(usageCsv([lunch]).split('\r\n')[1], endsWith(',Terkonfirmasi,,,×20 (12:00)'));
    final both = _b(
      'u2',
      'Budi',
      '2026-10-01T02:00:00Z',
      240,
      catering: [c(1, '2026-10-01T05:00:00Z', type: 'snack_lunch'), c(2, '2026-10-01T06:00:00Z')],
    );
    expect(usageCsv([both]).split('\r\n')[1], endsWith(',Terkonfirmasi,×20 (12:00),×20 (13:00),×20 (12:00)'));
    expect(cateringTotals([lunch, both]), (snack: 40, lunch: 40));
  });

  test('usageCsv lists snack 1 and snack 2, skipping cancelled servings', () {
    Map<String, dynamic> c(int seq, String at, {String status = 'pending'}) => {
      'id': 'c$seq',
      'sequence': seq,
      'catering_type': 'snack',
      'quantity': 20,
      'serving_at': at,
      'status': status,
    };
    final b = _b(
      'u1',
      'Ani',
      '2026-10-01T02:00:00Z',
      240,
      catering: [c(2, '2026-10-01T05:00:00Z'), c(1, '2026-10-01T02:30:00Z')],
    );
    expect(cateringSummary(b), ['Snack 1 ×20 (09:30)', 'Snack 2 ×20 (12:00)']);
    expect(usageCsv([b]).split('\r\n')[1], endsWith(',Terkonfirmasi,×20 (09:30),×20 (12:00),'));

    final cancelled = _b(
      'u1',
      'Ani',
      '2026-10-01T02:00:00Z',
      60,
      catering: [c(1, '2026-10-01T02:30:00Z', status: 'cancelled')],
    );
    expect(cateringSummary(cancelled), isEmpty);
  });
}
