import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spark/core/app_failure.dart';
import 'package:spark/features/auth/data/auth_repository.dart';
import 'package:spark/features/auth/presentation/login_page.dart';
import 'package:spark/features/rooms/data/rooms_repository.dart';
import 'package:spark/features/rooms/domain/room_availability.dart';
import 'package:spark/features/rooms/presentation/availability_page.dart';

class FakeRooms implements RoomsRepository {
  FakeRooms(this.result);

  Future<List<RoomAvailability>> Function() result;
  int calls = 0;

  @override
  Future<List<RoomAvailability>> availability({
    required DateTime startUtc,
    required DateTime endUtc,
    int? participantCount,
  }) {
    calls++;
    return result();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuth implements AuthRepository {
  final attempts = <String>[];

  @override
  Future<void> signIn(String email, String password) async {
    attempts.add(email);
    throw const AppFailure('AUTH', 'Email atau kata sandi salah.');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

RoomAvailability room(String name, AvailabilityStatus status, [String? reason]) => RoomAvailability(
  roomId: name,
  name: name,
  code: name,
  minCapacity: 1,
  maxCapacity: 15,
  status: status,
  reason: reason,
);

Widget host(Widget child, List overrides, {bool scroll = true}) => ProviderScope(
  overrides: [...overrides],
  retry: (_, _) => null,
  child: MaterialApp(
    home: scroll ? Scaffold(body: SingleChildScrollView(child: child)) : child,
  ),
);

void main() {
  setUpAll(() => initializeDateFormatting('id'));

  testWidgets('availability shows each status as text, not only color', (tester) async {
    final fake = FakeRooms(
      () async => [
        room('R. Anwijzing', AvailabilityStatus.available),
        room('R. UBP A', AvailabilityStatus.pending, 'Ada pengajuan yang menunggu persetujuan.'),
        room('R. PLTD', AvailabilityStatus.maintenance, 'Ruangan sedang maintenance/ditutup.'),
      ],
    );
    await tester.pumpWidget(host(const AvailabilityPanel(), [roomsRepositoryProvider.overrideWithValue(fake)]));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();

    expect(find.text('Tersedia'), findsOneWidget);
    expect(find.text('Menunggu persetujuan'), findsOneWidget);
    expect(find.text('Maintenance'), findsOneWidget);
    expect(find.textContaining('Ruangan sedang maintenance'), findsOneWidget);
  });

  testWidgets('availability shows backend error and retries', (tester) async {
    final fake = FakeRooms(() async => throw const AppFailure('NETWORK', 'Tidak dapat terhubung ke server.'));
    await tester.pumpWidget(host(const AvailabilityPanel(), [roomsRepositoryProvider.overrideWithValue(fake)]));
    await tester.pumpAndSettle();
    expect(find.text('Tidak dapat terhubung ke server.'), findsOneWidget);

    fake.result = () async => [];
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(fake.calls, 2);
    expect(find.text('Belum ada data ruangan.'), findsOneWidget);
  });

  testWidgets('login validates input and shows auth errors', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(host(const LoginPage(), [authRepositoryProvider.overrideWithValue(auth)], scroll: false));

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pump();
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(auth.attempts, isEmpty);

    await tester.enterText(find.byType(TextFormField).first, 'pegawai@contoh.id');
    await tester.enterText(find.byType(TextFormField).last, 'salah');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await tester.pumpAndSettle();
    expect(auth.attempts, ['pegawai@contoh.id']);
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
  });
}
