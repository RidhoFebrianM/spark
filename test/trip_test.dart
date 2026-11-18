import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/reports/usage_report_page.dart';
import 'package:spark/features/trips/trips.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  final base = {
    'id': 't1',
    'booking_code': 'DNS-20261118-00001',
    'organizer_id': 'u1',
    'organizer': {'full_name': 'Budi'},
    'purpose': 'Inspeksi',
    'destination': 'PLTU Tanjung Balai Karimun',
    'start_at': '2026-11-18T00:00:00+00:00',
    'end_at': '2026-11-20T10:00:00+00:00',
    'status': 'pending_approval',
  };

  test('OfficialTrip.fromJson keeps members in filing order', () {
    final t = OfficialTrip.fromJson({
      ...base,
      'members': [
        {'profile_id': null, 'full_name': 'Andi', 'position': 'Operator', 'sort_order': 2},
        {'profile_id': 'u1', 'full_name': 'Budi', 'position': null, 'sort_order': 1},
      ],
    });
    expect(t.status, BookingStatus.pendingApproval);
    expect(t.organizerName, 'Budi');
    expect([for (final m in t.members) m.fullName], ['Budi', 'Andi']);
    expect(t.members.last.profileId, isNull);
  });

  test('OfficialTrip.fromJson tolerates missing members and pickup', () {
    final t = OfficialTrip.fromJson(base);
    expect(t.members, isEmpty);
    expect(t.pickupLocation, isNull);
    expect(OfficialTrip.fromJson({...base, 'pickup_location': 'Lobi UBP'}).pickupLocation, 'Lobi UBP');
  });

  test('TripMember.toJson trims the typed name', () {
    expect(const TripMember(fullName: ' Andi ').toJson(), {
      'profile_id': null,
      'full_name': 'Andi',
      'position': null,
      'phone': null,
    });
  });

  test('normalizePhone strips separators like the server', () {
    expect(normalizePhone('+62 812-3456.7890'), '+6281234567890');
    expect(normalizePhone('(0812) 3456 789'), '08123456789');
  });

  test('trip report: members with position and phone, pickup, recap per destination', () {
    final t = OfficialTrip.fromJson({
      ...base,
      'pickup_location': 'Pelabuhan Sri Bintan Pura',
      'members': [
        {'profile_id': 'u1', 'full_name': 'Budi', 'position': null, 'phone': '0812345678', 'sort_order': 1},
        {'profile_id': null, 'full_name': 'Andi', 'position': 'Operator', 'phone': null, 'sort_order': 2},
      ],
    });
    expect(tripMembersText(t), 'Budi (0812345678); Andi (Operator)');
    final r = tripReport([t, OfficialTrip.fromJson(base)], 'Nov 2026');
    expect(r.summary, [('Dinas', '2'), ('Orang', '2'), ('Tujuan', '1')]);
    expect(r.tables.first.rows, [
      ['1', 'PLTU Tanjung Balai Karimun', '2', '2'],
    ]);
    expect(r.tables.last.rows.first[8], 'Pelabuhan Sri Bintan Pura (07:00)');
    expect(r.tables.last.rows.last[8], '-');
    expect(tripCsv([t]).split('\r\n'), hasLength(2));
  });
}
