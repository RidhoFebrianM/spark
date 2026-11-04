import 'package:flutter_test/flutter_test.dart';
import 'package:spark/core/app_failure.dart';
import 'package:spark/core/jakarta_time.dart';
import 'package:spark/features/dashboard/home_page.dart';
import 'package:spark/features/rooms/domain/room_availability.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AppFailure.from', () {
    test('parses coded backend messages', () {
      final f = AppFailure.from(
        const PostgrestException(message: 'CONFLICT: Ruangan sudah dipesan pada waktu tersebut.', code: '23P01'),
      );
      expect(f.code, 'CONFLICT');
      expect(f.message, 'Ruangan sudah dipesan pada waktu tersebut.');
    });

    test('hides uncoded backend details', () {
      final f = AppFailure.from(const PostgrestException(message: 'relation "x" does not exist', code: '42P01'));
      expect(f, AppFailure.unknown);
    });

    test('maps permission errors and bad credentials', () {
      expect(AppFailure.from(const PostgrestException(message: 'permission denied', code: '42501')).code, 'FORBIDDEN');
      expect(
        AppFailure.from(const AuthException('x', code: 'invalid_credentials')).message,
        'Email atau kata sandi salah.',
      );
    });
  });

  test('Jakarta wall-clock converts to UTC+7 regardless of device zone', () {
    final utc = jakartaToUtc(DateTime(2026, 10, 23), 9, 30);
    expect(utc, DateTime.utc(2026, 10, 23, 2, 30));
    expect(utcToJakarta(utc).hour, 9);
    expect(jakartaToUtc(DateTime(2026, 10, 23), 3, 0), DateTime.utc(2026, 10, 22, 20));
  });

  test('availability status parsing falls back to unavailable', () {
    expect(AvailabilityStatus.parse('pending'), AvailabilityStatus.pending);
    expect(AvailabilityStatus.parse('something_new'), AvailabilityStatus.unavailable);
  });

  test('next-meeting countdown text', () {
    final now = DateTime.now().toUtc();
    expect(startsIn(now.add(const Duration(minutes: 25)), now), 'Mulai dalam 25 menit');
    expect(startsIn(jakartaToUtc(todayInJakarta().add(const Duration(days: 1)), 9, 0), now), 'Besok, 09:00');
    expect(startsIn(jakartaToUtc(todayInJakarta().add(const Duration(days: 5)), 9, 0), now), '5 hari lagi');
  });
}
