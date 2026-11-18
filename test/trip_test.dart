import 'package:flutter_test/flutter_test.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/trips/trips.dart';

void main() {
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
}
