import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/vehicles/vehicles.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  test('fmtTrip shows one date for a same-day trip and both for a multi-day trip', () {
    final s = DateTime.utc(2026, 11, 5, 1); // 08:00 WIB
    expect(fmtTrip(s, DateTime.utc(2026, 11, 5, 10)), 'Kam, 5 Nov 2026 · 08:00–17:00 WIB');
    expect(fmtTrip(s, DateTime.utc(2026, 11, 6, 10)), 'Kam, 5 Nov 2026 08:00 – Jum, 6 Nov 2026 17:00 WIB');
  });

  test('VehicleBooking.fromJson reads joined car and organizer', () {
    final b = VehicleBooking.fromJson({
      'id': 'v1',
      'booking_code': 'MBL-20261105-00001',
      'organizer_id': 'u1',
      'organizer': {'full_name': 'Budi'},
      'vehicle': {'name': 'Innova', 'plate_number': 'B 1 UJI'},
      'purpose': 'Rapat',
      'destination': 'Kantor Pusat',
      'passenger_count': 3,
      'start_at': '2026-11-05T01:00:00+00:00',
      'end_at': '2026-11-05T10:00:00+00:00',
      'status': 'pending_approval',
    });
    expect(b.status, BookingStatus.pendingApproval);
    expect(b.vehicleName, 'Innova');
    expect(b.organizerName, 'Budi');
    expect(b.startAt, DateTime.utc(2026, 11, 5, 1));
  });
}
