import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spark/core/jakarta_time.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/features/bookings/data/bookings_repository.dart';
import 'package:spark/features/bookings/domain/booking_draft.dart';
import 'package:spark/features/bookings/presentation/booking_wizard_page.dart';
import 'package:spark/features/rooms/data/rooms_repository.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  group('BookingDraft.toParams', () {
    test('converts WIB wall-clock to UTC and omits unrequested services', () {
      final d = BookingDraft()
        ..title = '  Rapat koordinasi  '
        ..day = DateTime(2026, 10, 23)
        ..start = const TimeOfDay(hour: 9, minute: 0)
        ..end = const TimeOfDay(hour: 10, minute: 30)
        ..participantCount = 12
        ..roomId = 'r1';
      final p = d.toParams();
      expect(p['p_title'], 'Rapat koordinasi');
      expect(p['p_start_at'], '2026-10-23T02:00:00.000Z');
      expect(p['p_end_at'], '2026-10-23T03:30:00.000Z');
      expect(p['p_catering'], isNull);
      expect(p['p_transport'], isEmpty);
      expect(p['p_facilities'], isEmpty);
      expect(p['p_agenda'], isNull);
    });

    test('catering defaults to participant count; pickup included only when requested', () {
      final d = BookingDraft()
        ..participantCount = 20
        ..cateringType = 'snack'
        ..needsPickup = true
        ..guestName = 'Narasumber'
        ..pickupLocation = 'Bandara';
      final p = d.toParams();
      expect((p['p_catering'] as List).single['quantity'], 20);
      expect((p['p_transport'] as List).single['guest_name'], 'Narasumber');
    });

    test('snack 2 is sent as a second snack serving, only when snack is ordered', () {
      final d = BookingDraft()
        ..participantCount = 20
        ..cateringType = 'snack'
        ..snack2 = true
        ..snack2Quantity = 15;
      var items = d.toParams()['p_catering'] as List;
      expect(items, hasLength(2));
      expect(items[1]['catering_type'], 'snack');
      expect(items[1]['quantity'], 15);
      // Default serving time: halfway through 09:00–10:00.
      expect(items[1]['serving_at'], jakartaToUtc(d.day, 9, 30).toIso8601String());

      d.cateringType = 'lunch';
      items = d.toParams()['p_catering'] as List;
      expect(items, hasLength(1), reason: 'lunch alone has no snack 2');
    });

    test('changing room clears room-specific choices', () {
      final d = BookingDraft()
        ..selectRoom('a', 'A')
        ..layoutType = 'u_shape';
      d.facilities['tv'] = 1;
      d.selectRoom('a', 'A');
      expect(d.facilities, isNotEmpty, reason: 'same room keeps choices');
      d.selectRoom('b', 'B');
      expect(d.layoutType, isNull);
      expect(d.facilities, isEmpty);
    });
  });

  testWidgets('wizard validates each step and keeps data when going back', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomsProvider.overrideWith((ref) async => []),
          approvalRequiredProvider.overrideWith((ref) async => true),
        ],
        retry: (_, _) => null,
        child: const MaterialApp(home: BookingWizardPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjut').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Judul rapat wajib diisi.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Judul rapat *').hitTestable(), 'Rapat evaluasi');
    await tester.tap(find.text('Lanjut').hitTestable());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjut').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Masukkan jumlah peserta (minimal 1).'), findsOneWidget);

    await tester.tap(find.text('Kembali').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Rapat evaluasi').hitTestable(), findsOneWidget);
  });
}
