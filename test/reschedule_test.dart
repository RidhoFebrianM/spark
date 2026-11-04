import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/auth/data/auth_repository.dart';
import 'package:spark/features/auth/domain/user_profile.dart';
import 'package:spark/features/bookings/data/bookings_repository.dart';
import 'package:spark/features/bookings/domain/booking.dart';
import 'package:spark/features/bookings/presentation/booking_detail_page.dart';

class _Auth implements AuthRepository {
  @override
  String? get userId => 'me';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Bookings implements BookingsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  BookingDetail detail(String status) {
    final start = DateTime.now().toUtc().add(const Duration(days: 2));
    final s = DateTime.utc(start.year, start.month, start.day, 2); // 09:00 WIB
    return BookingDetail.fromJson({
      'id': 'b1',
      'booking_code': 'SPK-1',
      'title': 'Rapat',
      'organizer_id': 'me',
      'room_id': 'r1',
      'start_at': s.toIso8601String(),
      'end_at': s.add(const Duration(hours: 1)).toIso8601String(),
      'participant_count': 5,
      'participant_type': 'internal',
      'meeting_mode': 'offline',
      'status': status,
    });
  }

  Future<void> pump(WidgetTester tester, BookingDetail d) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_Auth()),
          bookingsRepositoryProvider.overrideWithValue(_Bookings()),
          currentProfileProvider.overrideWith((ref) async => const UserProfile(fullName: 'Saya', roles: {'employee'})),
          bookingDetailProvider('b1').overrideWith((ref) async => d),
        ],
        child: const MaterialApp(home: BookingDetailPage(id: 'b1')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('owner can open reschedule; save stays disabled until the time changes', (tester) async {
    await pump(tester, detail('confirmed'));
    await tester.ensureVisible(find.text('Ubah jadwal'));
    await tester.tap(find.text('Ubah jadwal'));
    await tester.pumpAndSettle();

    expect(find.text('09:00 WIB'), findsOneWidget);
    expect(find.text('10:00 WIB'), findsOneWidget);
    final save = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan'));
    expect(save.onPressed, isNull);
  });

  testWidgets('no reschedule for finished bookings', (tester) async {
    await pump(tester, detail('cancelled'));
    expect(find.text('Ubah jadwal'), findsNothing);
  });
}
