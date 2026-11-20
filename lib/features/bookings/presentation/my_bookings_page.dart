import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../../trips/trip_pages.dart';
import '../../trips/trips.dart';
import '../../vehicles/vehicle_pages.dart';
import '../../vehicles/vehicles.dart';
import '../data/bookings_repository.dart';
import '../domain/booking.dart';
import 'booking_card.dart';

/// One row of the "Pemesanan" tab: a room booking, car booking, or official trip.
typedef Activity = ({DateTime startAt, DateTime endAt, BookingStatus status, Widget tile});

/// Every activity of the user (rooms, cars, trips) so the history never misses one.
// shortcut: each list is capped by PostgREST max rows (1000); paginate with .range() if a user exceeds it.
final myActivitiesProvider = FutureProvider.autoDispose<List<Activity>>((ref) async {
  final (rooms, cars, trips) = await (
    ref.watch(myBookingsProvider.future),
    ref.watch(myVehicleBookingsProvider.future),
    ref.watch(myTripsProvider.future),
  ).wait;
  return [
    for (final b in rooms) (startAt: b.startAt, endAt: b.endAt, status: b.status, tile: BookingCard(booking: b)),
    for (final b in cars) (startAt: b.startAt, endAt: b.endAt, status: b.status, tile: VehicleBookingTile(booking: b)),
    for (final t in trips)
      (startAt: t.startAt, endAt: t.endAt, status: t.status, tile: TripTile(trip: t, showOrganizer: true)),
  ];
});

/// "Pemesanan" tab: all of the user's activities, active and history (PRD 8.4, 8.5).
class MyBookingsPage extends ConsumerStatefulWidget {
  const MyBookingsPage({super.key});

  @override
  ConsumerState<MyBookingsPage> createState() => _MyBookingsPageState();
}

class _MyBookingsPageState extends ConsumerState<MyBookingsPage> {
  bool _active = true;

  /// Active: by day ("Hari ini", "Besok", "Sabtu, 24 Oktober"); history: by month.
  String _group(Activity b) {
    final d = utcToJakarta(b.startAt);
    if (!_active) return DateFormat('MMMM y', 'id').format(d);
    final days = DateTime(d.year, d.month, d.day).difference(todayInJakarta()).inDays;
    return switch (days) {
      <= 0 => 'Hari ini',
      1 => 'Besok',
      _ => DateFormat('EEEE, d MMMM', 'id').format(d),
    };
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final bookings = ref.watch(myActivitiesProvider);
    bool isActive(Activity b) => b.status.isActive && b.endAt.isAfter(now);
    final all = bookings.value;
    return Scaffold(
      backgroundColor: Colors.transparent,
      // Scaffold ignores bottom padding when placing the FAB; lift it above the floating nav bar.
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: FloatingActionButton.extended(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (sheet) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (icon, label, path) in const [
                    (Icons.meeting_room_outlined, 'Pesan Ruang Rapat', '/pesan'),
                    (Icons.directions_car_outlined, 'Pesan Mobil', '/mobil/pesan'),
                    (Icons.luggage_outlined, 'Ajukan Dinas', '/dinas/ajukan'),
                  ])
                    ListTile(
                      leading: Icon(icon, color: PlnColors.blue),
                      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: () {
                        Navigator.pop(sheet);
                        context.push(path);
                      },
                    ),
                ],
              ),
            ),
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          icon: const Icon(Icons.add),
          label: const Text('Pesan', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () {
          ref
            ..invalidate(myBookingsProvider)
            ..invalidate(myVehicleBookingsProvider)
            ..invalidate(myTripsProvider);
          return ref.refresh(myActivitiesProvider.future).then((_) {}, onError: (_) {});
        },
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 96 + MediaQuery.paddingOf(context).bottom),
          children: [
            _Toggle(
              active: _active,
              activeCount: all?.where(isActive).length,
              historyCount: all?.where((b) => !isActive(b)).length,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 4),
            AsyncSection(
              value: bookings,
              onRetry: () => ref
                ..invalidate(myBookingsProvider)
                ..invalidate(myVehicleBookingsProvider)
                ..invalidate(myTripsProvider),
              builder: (all) {
                final list = [
                  for (final b in all)
                    if (isActive(b) == _active) b,
                ]..sort((a, b) => _active ? a.startAt.compareTo(b.startAt) : b.startAt.compareTo(a.startAt));
                if (list.isEmpty) return _Empty(active: _active);
                String? last;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final b in list) ...[if (_group(b) != last) _GroupHeader(last = _group(b)), b.tile],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill switch with a sliding highlight.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.active, required this.activeCount, required this.historyCount, required this.onChanged});

  final bool active;
  final int? activeCount;
  final int? historyCount;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 50,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: PlnColors.border),
    ),
    child: Stack(
      children: [
        AnimatedAlign(
          alignment: active ? Alignment.centerLeft : Alignment.centerRight,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          child: FractionallySizedBox(
            widthFactor: 0.5,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(color: PlnColors.blue, borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        Positioned.fill(
          child: Row(
            children: [
              _segment(Icons.event_available, 'Aktif', activeCount, active, () => onChanged(true)),
              _segment(Icons.history, 'Riwayat', historyCount, !active, () => onChanged(false)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _segment(IconData icon, String label, int? count, bool selected, VoidCallback onTap) {
    final fg = selected ? Colors.white : PlnColors.muted;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontWeight: FontWeight.w700, color: fg),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.25) : PlnColors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PlnColors.muted, letterSpacing: 0.3),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PlnColors.border),
    ),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: PlnColors.blue.withValues(alpha: 0.1), shape: BoxShape.circle),
          child: Icon(active ? Icons.event_note_outlined : Icons.history, size: 30, color: PlnColors.blue),
        ),
        const SizedBox(height: 14),
        Text(
          active ? 'Belum ada pemesanan aktif.' : 'Belum ada riwayat pemesanan.',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: PlnColors.ink),
        ),
        const SizedBox(height: 4),
        Text(
          active
              ? 'Pesan ruang rapat dalam beberapa langkah.'
              : 'Pemesanan ruang, mobil, dan dinas yang selesai atau dibatalkan muncul di sini.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: PlnColors.muted),
        ),
      ],
    ),
  );
}
