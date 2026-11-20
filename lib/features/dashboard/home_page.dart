import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../auth/data/auth_repository.dart';
import '../bookings/data/bookings_repository.dart';
import '../notifications/push.dart';
import '../bookings/domain/booking.dart';
import '../bookings/presentation/approval_inbox_page.dart';
import '../rooms/data/rooms_repository.dart';
import '../rooms/presentation/availability_page.dart';
import '../schedule/presentation/schedule_page.dart';
import '../trips/trips.dart';
import '../vehicles/vehicles.dart';

/// Beranda (PRD 4.2, 8.3): main action first, then what needs attention, then availability.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final roles = profile?.roles ?? const <String>{};
    final isApprover = roles.contains('approver') || roles.contains('super_admin');
    final isFacilityAdmin = roles.contains('facility_admin') || roles.contains('super_admin');
    final isSuperAdmin = roles.contains('super_admin');
    // Employees get a short home (client request 2026-11-18): only the booking buttons and stats.
    final isEmployee = !isApprover && !isFacilityAdmin;
    final bookings = ref.watch(myBookingsProvider);
    final pending = isApprover
        ? (ref.watch(pendingApprovalsProvider).value?.length ?? 0) +
              (ref.watch(pendingVehicleBookingsProvider).value?.length ?? 0) +
              (ref.watch(pendingTripsProvider).value?.length ?? 0)
        : 0;

    final now = DateTime.now().toUtc();
    final upcoming = [
      for (final b in bookings.value ?? const <Booking>[])
        if (b.status.isActive && b.endAt.isAfter(now)) b,
    ]..sort((a, b) => a.startAt.compareTo(b.startAt));

    var i = 0;
    Widget enter(Widget child) => _Enter(index: i++, child: child);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(myBookingsProvider);
        ref.invalidate(pendingApprovalsProvider);
        ref.invalidate(pendingVehicleBookingsProvider);
        ref.invalidate(pendingTripsProvider);
        ref.invalidate(availabilityProvider);
        ref.invalidate(roomsProvider);
        ref.invalidate(scheduleProvider);
        ref.invalidate(vehiclesNowProvider);
        ref.invalidate(myVehicleBookingsProvider);
        ref.invalidate(myTripsProvider);
      },
      // Column, not ListView: the page is short, and sections stay built so their entrance doesn't replay on scroll.
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            enter(_Hero(name: profile?.fullName, department: profile?.departmentName)),
            _PushCard(isAdmin: isApprover),
            const SizedBox(height: 14),
            enter(const _Stats()),
            if (pending > 0) ...[const SizedBox(height: 12), enter(_AttentionBanner(count: pending))],
            // Employees see their own requests still waiting for approval.
            if (isEmployee)
              enter(
                PendingSections(
                  rooms: bookings.whenData(
                    (l) => [
                      for (final b in l)
                        if (_waiting(b.status, b.endAt, now)) b,
                    ],
                  ),
                  cars: ref
                      .watch(myVehicleBookingsProvider)
                      .whenData(
                        (l) => [
                          for (final b in l)
                            if (_waiting(b.status, b.endAt, now)) b,
                        ],
                      ),
                  trips: ref
                      .watch(myTripsProvider)
                      .whenData(
                        (l) => [
                          for (final t in l)
                            if (_waiting(t.status, t.endAt, now)) t,
                        ],
                      ),
                  onRetry: () => ref
                    ..invalidate(myBookingsProvider)
                    ..invalidate(myVehicleBookingsProvider)
                    ..invalidate(myTripsProvider),
                ),
              ),
            if (!isEmployee) ...[
              enter(const SectionTitle('Rapat berikutnya')),
              enter(
                AsyncSection(
                  value: bookings,
                  onRetry: () => ref.invalidate(myBookingsProvider),
                  builder: (_) => upcoming.isEmpty ? const _EmptyNext() : _NextMeeting(booking: upcoming.first),
                ),
              ),
            ],
            if (!isEmployee) enter(const SectionTitle('Menu cepat')),
            if (!isEmployee)
              enter(
                _QuickActions(
                  actions: [
                    _Action(Icons.calendar_month_outlined, 'Jadwal', PlnColors.success, () => context.go('/jadwal')),
                    _Action(Icons.history, 'Riwayat', PlnColors.navy, () => context.go('/pemesanan')),
                    _Action(
                      Icons.directions_car_outlined,
                      'Pesan Mobil',
                      PlnColors.blue,
                      () => context.push('/mobil/pesan'),
                    ),
                    _Action(
                      Icons.luggage_outlined,
                      'Ajukan Dinas',
                      PlnColors.success,
                      () => context.push('/dinas/ajukan'),
                    ),
                    _Action(
                      Icons.notifications_outlined,
                      'Notifikasi',
                      PlnColors.warning,
                      () => context.push('/notifikasi'),
                    ),
                    if (isApprover)
                      _Action(
                        Icons.fact_check_outlined,
                        'Persetujuan',
                        PlnColors.red,
                        () => context.push('/persetujuan'),
                        badge: pending,
                      ),
                    if (isFacilityAdmin)
                      _Action(
                        Icons.meeting_room_outlined,
                        'Kelola Ruangan',
                        PlnColors.blue,
                        () => context.push('/admin/ruangan'),
                      ),
                    if (isSuperAdmin)
                      _Action(
                        Icons.car_rental_outlined,
                        'Kelola Mobil',
                        PlnColors.navy,
                        () => context.push('/admin/mobil'),
                      ),
                    if (isSuperAdmin)
                      _Action(
                        Icons.manage_accounts_outlined,
                        'Kelola Akun',
                        PlnColors.navy,
                        () => context.push('/admin/akun'),
                      ),
                    if (isSuperAdmin)
                      _Action(
                        Icons.assessment_outlined,
                        'Laporan Ruang',
                        PlnColors.success,
                        () => context.push('/admin/laporan'),
                      ),
                    if (isSuperAdmin)
                      _Action(
                        Icons.query_stats,
                        'Laporan Mobil',
                        PlnColors.success,
                        () => context.push('/admin/laporan-mobil'),
                      ),
                    if (isSuperAdmin)
                      _Action(
                        Icons.summarize_outlined,
                        'Laporan Dinas',
                        PlnColors.success,
                        () => context.push('/admin/laporan-dinas'),
                      ),
                  ],
                ),
              ),
            if (!isEmployee) ...[
              // Always shown (empty state included) so the section never silently disappears.
              enter(
                SectionTitle(
                  'Jadwal terdekat',
                  trailing: TextButton(onPressed: () => context.go('/pemesanan'), child: const Text('Riwayat')),
                ),
              ),
              if (upcoming.length > 1)
                for (final (k, b) in upcoming.skip(1).take(3).indexed)
                  enter(_TimelineItem(booking: b, last: k == math.min(3, upcoming.length - 1) - 1))
              else if (bookings.hasValue)
                enter(_TimelineEmpty(hasNext: upcoming.isNotEmpty)),
            ],
            if (!isEmployee) ...[enter(const SectionTitle('Cek ketersediaan ruang')), enter(const AvailabilityPanel())],
          ],
        ),
      ),
    );
  }
}

/// One-shot fade + rise on first build, staggered by position. Cheap: no layers kept after it ends.
class _Enter extends StatelessWidget {
  const _Enter({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final start = math.min(index * 0.07, 0.5);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, t, child) => t == 1
          ? child!
          : Opacity(
              opacity: t,
              child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
            ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({this.name, this.department});

  final String? name;
  final String? department;

  static String _greeting(int h) => h < 11
      ? 'Selamat pagi'
      : h < 15
      ? 'Selamat siang'
      : h < 18
      ? 'Selamat sore'
      : 'Selamat malam';

  ////----/////

  @override
  Widget build(BuildContext context) {
    final local = utcToJakarta(DateTime.now());
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF082F4D), PlnColors.navy, PlnColors.blue],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CustomPaint(
          painter: _OrbitPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.wb_sunny_outlined, size: 14, color: PlnColors.yellow),
                      const SizedBox(width: 6),
                      Text(
                        DateFormat('EEEE, d MMMM y', 'id').format(local),
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(_greeting(local.hour), style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  name ?? '…',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.15),
                ),
                if (department != null) ...[
                  const SizedBox(height: 4),
                  Text(department!, style: TextStyle(color: Colors.white.withValues(alpha: 0.75))),
                ],
                const SizedBox(height: 18),
                Row(
                  spacing: 8,
                  children: [
                    _HeroButton(
                      Icons.meeting_room_outlined,
                      'Pesan Ruang',
                      () => context.push('/pesan'),
                      primary: true,
                    ),
                    _HeroButton(Icons.directions_car_outlined, 'Pesan Mobil', () => context.push('/mobil/pesan')),
                    _HeroButton(Icons.luggage_outlined, 'Ajukan Dinas', () => context.push('/dinas/ajukan')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the hero's three booking shortcuts; room booking stays the yellow primary.
class _HeroButton extends StatelessWidget {
  const _HeroButton(this.icon, this.label, this.onTap, {this.primary = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Expanded(
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: primary ? PlnColors.yellow : Colors.white.withValues(alpha: 0.16),
        foregroundColor: primary ? PlnColors.navy : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
      ),
      onPressed: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icon, size: 26),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    ),
  );
}

////----/////

/// The atom orbits from the SPARK logo, faint, in the hero's top-right corner.
class _OrbitPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.13);
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.28);
    final c = Offset(size.width * 0.86, size.height * 0.22);
    final r = Size(size.height * 0.95, size.height * 0.36);
    for (final angle in [-0.6, 0.6]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), line);
      for (final t in [0.4, 2.2, 3.9]) {
        canvas.drawCircle(Offset(math.cos(t) * r.width / 2, math.sin(t) * r.height / 2), 4, dot);
      }
      canvas.restore();
    }
    canvas.drawCircle(c, 7, Paint()..color = PlnColors.yellow.withValues(alpha: 0.55));
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 1.05),
      size.height * 0.5,
      Paint()..color = Colors.white.withValues(alpha: 0.05),
    );
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => false;
}

bool _waiting(BookingStatus status, DateTime endAt, DateTime now) =>
    status == BookingStatus.pendingApproval && endAt.isAfter(now);

/// Three quick facts for right now: free rooms, free cars, and the user's active business trips.
class _Stats extends ConsumerWidget {
  const _Stats();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now().toUtc();
    final rooms = ref.watch(roomsProvider).value;
    final schedule = ref.watch(scheduleProvider(todayInJakarta())).value;
    final cars = ref.watch(vehiclesNowProvider).value;
    final trips = ref.watch(myTripsProvider).value;
    // shortcut: ignores room opening hours, so a room outside its hours still counts as free; add if users complain.
    final freeRooms = rooms == null || schedule == null
        ? '–'
        : '${rooms.where((r) => !schedule.any((e) => e.roomId == r.id && !e.startAt.isAfter(now) && e.endAt.isAfter(now))).length}/${rooms.length}';
    final freeCars = cars == null ? '–' : '${cars.where((v) => v.availability == 'available').length}/${cars.length}';
    final activeTrips = trips == null
        ? '–'
        : '${trips.where((t) => t.status == BookingStatus.confirmed && t.endAt.isAfter(now)).length}';
    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.meeting_room_outlined,
            color: PlnColors.blue,
            value: freeRooms,
            label: 'Ruang kosong',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            icon: Icons.directions_car_outlined,
            color: PlnColors.success,
            value: freeCars,
            label: 'Mobil tersedia',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatTile(
            icon: Icons.luggage_outlined,
            color: PlnColors.warning,
            value: activeTrips,
            label: 'Dinas aktif',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.icon, required this.color, required this.value, required this.label});

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: PlnColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(height: 10),
        Text(
          value,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: PlnColors.ink, height: 1),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: PlnColors.muted, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

class _AttentionBanner extends StatelessWidget {
  const _AttentionBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Material(
    color: PlnColors.yellow.withValues(alpha: 0.28),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/persetujuan'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.fact_check_outlined, color: PlnColors.navy),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '$count pengajuan menunggu persetujuan Anda',
                style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.navy),
              ),
            ),
            const Icon(Icons.chevron_right, color: PlnColors.navy),
          ],
        ),
      ),
    ),
  );
}

/// Spotlight for the nearest active booking, with a countdown that ticks every 30 s.
class _NextMeeting extends StatefulWidget {
  const _NextMeeting({required this.booking});

  final Booking booking;

  @override
  State<_NextMeeting> createState() => _NextMeetingState();
}

class _NextMeetingState extends State<_NextMeeting> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final now = DateTime.now().toUtc();
    final live = !now.isBefore(b.startAt);
    final progress = live
        ? (now.difference(b.startAt).inSeconds / b.endAt.difference(b.startAt).inSeconds).clamp(0.0, 1.0)
        : 0.0;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/booking/${b.id}'),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: live ? PlnColors.success.withValues(alpha: 0.5) : PlnColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _CountdownChip(text: live ? 'Sedang berlangsung' : startsIn(b.startAt, now), live: live),
                  const Spacer(),
                  StatusBadge(label: b.status.label, color: b.status.color, icon: b.status.icon),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    fmtTime(b.startAt),
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: PlnColors.ink, height: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 3),
                    child: Text(
                      '– ${fmtTime(b.endAt)} WIB',
                      style: const TextStyle(fontSize: 15, color: PlnColors.muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                b.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: PlnColors.ink),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  _Meta(Icons.meeting_room_outlined, b.roomName),
                  _Meta(Icons.event_outlined, fmtDate(b.startAt)),
                  _Meta(Icons.groups_outlined, '${b.participantCount} peserta'),
                ],
              ),
              if (live) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: PlnColors.success,
                    backgroundColor: PlnColors.success.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Selesai pukul ${fmtTime(b.endAt)} WIB',
                  style: const TextStyle(fontSize: 12, color: PlnColors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Mulai dalam 25 menit", "Hari ini · mulai dalam 2 j 10 m", "Besok, 09:00", or the date.
String startsIn(DateTime start, DateTime now) {
  final d = start.difference(now);
  final today = todayInJakarta();
  final day = utcToJakarta(start);
  final days = DateTime(day.year, day.month, day.day).difference(today).inDays;
  if (d.inMinutes < 60) return 'Mulai dalam ${math.max(d.inMinutes, 1)} menit';
  if (days == 0) return 'Hari ini · ${d.inHours} j ${d.inMinutes % 60} m lagi';
  if (days == 1) return 'Besok, ${fmtTime(start)}';
  return '$days hari lagi';
}

class _CountdownChip extends StatelessWidget {
  const _CountdownChip({required this.text, required this.live});

  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final color = live ? PlnColors.success : PlnColors.blue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(live ? Icons.circle : Icons.timer_outlined, size: live ? 9 : 14, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: PlnColors.muted),
      const SizedBox(width: 4),
      Text(text, style: const TextStyle(fontSize: 13, color: PlnColors.muted)),
    ],
  );
}

class _EmptyNext extends StatelessWidget {
  const _EmptyNext();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PlnColors.border),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PlnColors.blue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.event_available, color: PlnColors.blue, size: 28),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Belum ada rapat mendatang',
                style: TextStyle(fontWeight: FontWeight.w700, color: PlnColors.ink),
              ),
              SizedBox(height: 2),
              Text('Pesan ruang untuk rapat berikutnya.', style: TextStyle(fontSize: 13, color: PlnColors.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Action {
  const _Action(this.icon, this.label, this.color, this.onTap, {this.badge = 0});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final int badge;
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.actions});

  final List<_Action> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Even rows: fewest rows that fit, then spread tiles evenly (6 → 3+3, 5 → 3+2, 4 → one row).
      final maxColumns = box.maxWidth >= 600 ? 6 : 4;
      final rows = (actions.length / maxColumns).ceil();
      final columns = (actions.length / rows).ceil();
      const gap = 10.0;
      final w = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final a in actions)
            SizedBox(
              width: w,
              child: Semantics(
                button: true,
                label: a.badge > 0 ? '${a.label}, ${a.badge} menunggu' : a.label,
                excludeSemantics: true,
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: a.onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: PlnColors.border),
                      ),
                      child: Column(
                        children: [
                          Badge(
                            isLabelVisible: a.badge > 0,
                            label: Text('${a.badge}'),
                            backgroundColor: PlnColors.red,
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: a.color.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(a.icon, color: a.color),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 30, // two lines, so one- and two-line labels give equal tiles
                            child: Text(
                              a.label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: PlnColors.ink,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// "Jadwal terdekat" row: date block on a vertical rail, card with a status-colored accent.
class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.booking, required this.last});

  final Booking booking;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final day = utcToJakarta(b.startAt);
    final today = todayInJakarta();
    final isToday = day.year == today.year && day.month == today.month && day.day == today.day;
    final fg = isToday ? Colors.white : PlnColors.ink;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 56,
            child: Column(
              children: [
                Container(
                  width: 56,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: isToday ? PlnColors.blue : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isToday ? PlnColors.blue : PlnColors.border),
                  ),
                  child: Column(
                    children: [
                      Text(
                        isToday ? 'Hari ini' : DateFormat('EEE', 'id').format(day),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isToday ? Colors.white.withValues(alpha: 0.85) : PlnColors.muted,
                        ),
                      ),
                      Text(
                        '${day.day}',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg, height: 1.15),
                      ),
                      Text(
                        DateFormat('MMM', 'id').format(day),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
                      ),
                    ],
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(color: PlnColors.border, borderRadius: BorderRadius.circular(1)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 12),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.push('/booking/${b.id}'),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: PlnColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 4,
                          decoration: BoxDecoration(color: b.status.color, borderRadius: BorderRadius.circular(2)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: PlnColors.ink),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  const Icon(Icons.schedule, size: 15, color: PlnColors.blue),
                                  const SizedBox(width: 5),
                                  Text(
                                    '${fmtTime(b.startAt)}–${fmtTime(b.endAt)} WIB',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: PlnColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              _Meta(Icons.meeting_room_outlined, b.roomName),
                              const SizedBox(height: 8),
                              StatusBadge(label: b.status.label, color: b.status.color, icon: b.status.icon),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEmpty extends StatelessWidget {
  const _TimelineEmpty({required this.hasNext});

  final bool hasNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: PlnColors.border),
        ),
        child: const Icon(Icons.event_note_outlined, color: PlnColors.muted),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: PlnColors.border),
          ),
          child: Text(
            hasNext ? 'Tidak ada jadwal lain setelah rapat berikutnya.' : 'Jadwal rapat Anda akan muncul di sini.',
            style: const TextStyle(fontSize: 13, color: PlnColors.muted),
          ),
        ),
      ),
    ],
  );
}

/// Invites the user to turn on phone notifications; hidden once they are on (or impossible on this browser).
class _PushCard extends ConsumerStatefulWidget {
  const _PushCard({required this.isAdmin});

  final bool isAdmin;

  @override
  ConsumerState<_PushCard> createState() => _PushCardState();
}

class _PushCardState extends ConsumerState<_PushCard> {
  bool _busy = false;

  Future<void> _enable() async {
    setState(() => _busy = true);
    final problem = await ref.read(pushStatusProvider.notifier).enable();
    if (!mounted) return;
    setState(() => _busy = false);
    showSnack(context, problem ?? 'Notifikasi HP aktif.');
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(pushStatusProvider);
    if (status != 'default' && status != 'ios-install') return const SizedBox.shrink();
    final ios = status == 'ios-install';
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PlnColors.blue.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: PlnColors.blue.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: const Icon(Icons.notifications_active_outlined, color: PlnColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Aktifkan notifikasi HP',
                  style: TextStyle(fontWeight: FontWeight.w700, color: PlnColors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  ios
                      ? 'Di iPhone: install aplikasi dulu (Bagikan → Tambah ke Layar Utama), lalu buka dari ikon.'
                      : widget.isAdmin
                      ? 'Dapat kabar langsung saat ada pengajuan ruang baru, seperti pesan WhatsApp.'
                      : 'Dapat kabar langsung saat pemesanan Anda disetujui atau ditolak.',
                  style: const TextStyle(fontSize: 12.5, color: PlnColors.muted),
                ),
              ],
            ),
          ),
          if (!ios) ...[
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: _busy ? null : _enable,
              child: _busy
                  ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Aktifkan'),
            ),
          ],
        ],
      ),
    );
  }
}
