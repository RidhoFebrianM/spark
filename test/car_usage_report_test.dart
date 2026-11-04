import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/reports/usage_report_page.dart';
import 'package:spark/features/vehicles/vehicles.dart';

VehicleBooking _t(String plate, String car, String user, String start, int minutes, {String dest = 'GI Cawang'}) {
  final s = DateTime.parse(start);
  return VehicleBooking.fromJson({
    'id': '$plate$start',
    'booking_code': 'MBL-$plate',
    'organizer_id': user,
    'organizer': {'full_name': user},
    'vehicle': {'name': car, 'plate_number': plate},
    'purpose': 'Kunjungan',
    'destination': dest,
    'passenger_count': 2,
    'start_at': s.toIso8601String(),
    'end_at': s.add(Duration(minutes: minutes)).toIso8601String(),
    'status': 'confirmed',
  });
}

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  test('summarizeCarUsage groups per car, most trips first, multi-day durations counted', () {
    final cars = summarizeCarUsage([
      _t('B 2', 'Avanza', 'Ani', '2026-11-01T01:00:00Z', 60),
      _t('B 1', 'Innova', 'Ani', '2026-11-02T01:00:00Z', 60 * 32), // 08:00 → next day 16:00
      _t('B 1', 'Innova', 'Budi', '2026-11-05T01:00:00Z', 30),
    ]);
    expect(cars.map((c) => c.plateNumber), ['B 1', 'B 2']);
    expect(cars.first.total, const Duration(hours: 32, minutes: 30));
    expect(cars.first.users, {'Ani', 'Budi'});
  });

  test('carUsageCsv shows WIB date+time on both ends and neutralises formulas', () {
    final csv = carUsageCsv([_t('B 1', 'Innova', 'Ani', '2026-11-01T17:30:00Z', 60 * 24, dest: '=cmd')]).split('\r\n');
    expect(csv, hasLength(2));
    expect(csv[1], "Innova,B 1,MBL-B 1,2026-11-02 00:30,2026-11-03 00:30,1440,Ani,'=cmd,Kunjungan,2");
  });
}
