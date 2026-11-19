import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../rooms/domain/room.dart';
import '../../vehicles/vehicles.dart';

/// Schedule for one Jakarta calendar day.
final scheduleProvider = FutureProvider.autoDispose.family<List<ScheduleEntry>, DateTime>((ref, day) {
  final from = jakartaToUtc(day, 0, 0);
  return ref.watch(roomsRepositoryProvider).schedule(from, from.add(const Duration(days: 1)));
});

const _kinds = {
  'booked': ('Dipesan', PlnColors.blue),
  'pending': ('Menunggu persetujuan', PlnColors.warning),
  'maintenance': ('Maintenance', PlnColors.red),
};

String _hm(double h) => '${h.floor().toString().padLeft(2, '0')}:${((h % 1) * 60).round().toString().padLeft(2, '0')}';

/// "Jadwal" tab: daily timeline per room (PRD 4.3, 8.4). Other users' bookings show only as busy.
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key});

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  DateTime _day = todayInJakarta();
  String? _roomFilter;
  bool _cars = false;

  void _shift(int days) => setState(() => _day = _day.add(Duration(days: days)));

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: todayInJakarta().subtract(const Duration(days: 365)),
      lastDate: todayInJakarta().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _day = picked);
  }

  @override
  Widget build(BuildContext context) {
    final rooms = ref.watch(roomsProvider);
    final schedule = ref.watch(scheduleProvider(_day));
    return RefreshIndicator(
      onRefresh: () =>
          (_cars ? ref.refresh(vehicleDayProvider(_day).future) : ref.refresh(scheduleProvider(_day).future)).then(
            (_) {},
            onError: (_) {},
          ),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  _FilterChip(label: 'Ruangan', selected: !_cars, onTap: () => setState(() => _cars = false)),
                  _FilterChip(label: 'Mobil', selected: _cars, onTap: () => setState(() => _cars = true)),
                ],
              ),
            ),
          ),
          _WeekStrip(
            day: _day,
            onSelect: (d) => setState(() => _day = d),
            onPrevWeek: () => _shift(-7),
            onNextWeek: () => _shift(7),
            onPick: _pick,
          ),
          if (_cars)
            AsyncSection(
              value: ref.watch(vehicleDayProvider(_day)),
              onRetry: () => ref.invalidate(vehicleDayProvider(_day)),
              builder: (cars) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                    child: Text(
                      '${cars.where((v) => v.availability == 'available').length} dari ${cars.length} mobil kosong sepanjang hari',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
                    ),
                  ),
                  if (cars.isEmpty)
                    const MessageView(icon: Icons.directions_car_outlined, text: 'Belum ada mobil aktif.'),
                  for (final v in cars) _CarCard(vehicle: v),
                ],
              ),
            ),
          if (!_cars)
            if (rooms.value case final list?) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _FilterChip(
                      label: 'Semua ruangan',
                      selected: _roomFilter == null,
                      onTap: () => setState(() => _roomFilter = null),
                    ),
                    for (final r in list)
                      _FilterChip(
                        label: r.name,
                        selected: _roomFilter == r.id,
                        onTap: () => setState(() => _roomFilter = r.id),
                      ),
                  ],
                ),
              ),
            ],
          if (!_cars)
            AsyncSection(
              value: rooms,
              onRetry: () => ref.invalidate(roomsProvider),
              builder: (roomList) => AsyncSection(
                value: schedule,
                onRetry: () => ref.invalidate(scheduleProvider(_day)),
                builder: (entries) {
                  final shown = [
                    for (final r in roomList)
                      if (_roomFilter == null || _roomFilter == r.id) r,
                  ];
                  final free = shown.where((r) => !entries.any((e) => e.roomId == r.id)).length;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                        child: Text(
                          '$free dari ${shown.length} ruang kosong sepanjang hari',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            for (final k in [('Kosong', PlnColors.success), ..._kinds.values])
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: k.$2, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(k.$1, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
                                ],
                              ),
                          ],
                        ),
                      ),
                      for (final r in shown)
                        _RoomTimeline(
                          room: r,
                          day: _day,
                          entries: [
                            for (final e in entries)
                              if (e.roomId == r.id) e,
                          ]..sort((a, b) => a.startAt.compareTo(b.startAt)),
                        ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Month header with week navigation and a Monday–Sunday strip of the selected day's week.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.day,
    required this.onSelect,
    required this.onPrevWeek,
    required this.onNextWeek,
    required this.onPick,
  });

  final DateTime day;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPrevWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final today = todayInJakarta();
    final monday = day.subtract(Duration(days: day.weekday - 1));
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PlnColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  DateFormat('MMMM y', 'id').format(day),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: PlnColors.ink),
                ),
              ),
              if (day != today) TextButton(onPressed: () => onSelect(today), child: const Text('Hari ini')),
              IconButton(tooltip: 'Minggu sebelumnya', onPressed: onPrevWeek, icon: const Icon(Icons.chevron_left)),
              IconButton(
                tooltip: 'Pilih tanggal',
                onPressed: onPick,
                icon: const Icon(Icons.calendar_month_outlined, color: PlnColors.blue),
              ),
              IconButton(tooltip: 'Minggu berikutnya', onPressed: onNextWeek, icon: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: _DayCell(
                      date: monday.add(Duration(days: i)),
                      selected: monday.add(Duration(days: i)) == day,
                      isToday: monday.add(Duration(days: i)) == today,
                      onTap: () => onSelect(monday.add(Duration(days: i))),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.date, required this.selected, required this.isToday, required this.onTap});

  final DateTime date;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : PlnColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: DateFormat('EEEE d MMMM', 'id').format(date),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? PlnColors.blue : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: [
                    Text(
                      DateFormat('EEE', 'id').format(date),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: selected ? Colors.white.withValues(alpha: 0.85) : PlnColors.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${date.day}',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isToday ? (selected ? Colors.white : PlnColors.blue) : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? PlnColors.navy : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: selected ? PlnColors.navy : PlnColors.border),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : PlnColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// One car's status over the selected day; other users' trips stay hidden (see `vehicle_availability`).
class _CarCard extends StatelessWidget {
  const _CarCard({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final (label, color, icon) = switch (v.availability) {
      'available' => ('Kosong', PlnColors.success, Icons.check_circle),
      'pending' => ('Menunggu persetujuan', PlnColors.warning, Icons.hourglass_top),
      _ => ('Dipesan', PlnColors.blue, Icons.event),
    };
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PlnColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: PlnColors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.directions_car_outlined, color: PlnColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: PlnColors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  '${v.plateNumber} · ${v.seatCapacity} kursi',
                  style: const TextStyle(fontSize: 12.5, color: PlnColors.muted),
                ),
              ],
            ),
          ),
          StatusBadge(label: label, color: color, icon: icon),
        ],
      ),
    );
  }
}

class _RoomTimeline extends StatelessWidget {
  const _RoomTimeline({required this.room, required this.day, required this.entries});

  final Room room;
  final DateTime day;
  final List<ScheduleEntry> entries;

  double _hourOf(DateTime instant) {
    final local = utcToJakarta(instant);
    final dayStart = DateTime.utc(day.year, day.month, day.day);
    return local.difference(dayStart).inMinutes / 60;
  }

  @override
  Widget build(BuildContext context) {
    final open = room.openHour;
    final close = room.closeHour;
    final span = close - open;
    double frac(double h) => ((h - open) / span).clamp(0.0, 1.0);
    // Whole-hour ticks, at most 5 intervals; prefer a step that lands exactly on closing time.
    final step =
        [
          for (var s = 1; s <= 12; s++)
            if (span % s == 0 && span / s <= 5) s,
        ].firstOrNull ??
        (span / 4).ceil().clamp(1, 24);
    final ticks = [for (var h = open.ceil(); h <= close; h += step) h.toDouble()];
    final isToday = day == todayInJakarta();
    final now = _hourOf(DateTime.now().toUtc());
    final showNow = isToday && now > open && now < close;
    final free = entries.isEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: PlnColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: PlnColors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.meeting_room_outlined, color: PlnColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.name,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: PlnColors.ink),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.groups_outlined, size: 15, color: PlnColors.muted),
                        const SizedBox(width: 4),
                        Text(
                          '${room.minCapacity}–${room.maxCapacity} orang · ${_hm(open)}–${_hm(close)}',
                          style: const TextStyle(fontSize: 12.5, color: PlnColors.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: free ? 'Kosong' : '${entries.length} kegiatan',
                color: free ? PlnColors.success : PlnColors.blue,
                icon: free ? Icons.check_circle : Icons.event,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 30,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: PlnColors.success.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        for (final t in ticks)
                          if (t > open && t < close)
                            Positioned(
                              left: w * frac(t),
                              top: 6,
                              bottom: 6,
                              child: Container(width: 1, color: PlnColors.success.withValues(alpha: 0.3)),
                            ),
                        for (final e in entries)
                          Positioned(
                            left: w * frac(_hourOf(e.startAt)),
                            width: w * (frac(_hourOf(e.endAt)) - frac(_hourOf(e.startAt))),
                            top: 0,
                            bottom: 0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: _kinds[e.status]?.$2 ?? PlnColors.neutral,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        if (showNow)
                          Positioned(
                            left: w * frac(now) - 1,
                            top: -4,
                            bottom: -4,
                            child: Container(
                              width: 2,
                              decoration: BoxDecoration(color: PlnColors.red, borderRadius: BorderRadius.circular(1)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 14,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final t in ticks)
                          Positioned(
                            // Center the label on its tick, kept inside the card.
                            left: (w * frac(t) - 15).clamp(0.0, w - 30),
                            width: 30,
                            child: Text(
                              _hm(t),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 10.5, color: PlnColors.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (free)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: PlnColors.success),
                  SizedBox(width: 6),
                  Text(
                    'Kosong sepanjang hari.',
                    style: TextStyle(color: PlnColors.success, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          if (!free) const SizedBox(height: 6),
          for (final e in entries) _EntryRow(entry: e),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final ScheduleEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final color = _kinds[e.status]?.$2 ?? PlnColors.neutral;
    final canOpen = e.bookingId != null && e.title != null;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: PlnColors.background,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: canOpen ? () => context.push('/booking/${e.bookingId}') : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 4,
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${fmtTime(e.startAt)}–${fmtTime(e.endAt)} WIB',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: PlnColors.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          e.title ?? 'Sudah dipesan',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, color: PlnColors.ink),
                        ),
                        if (e.isMine)
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                Icon(Icons.person, size: 13, color: PlnColors.blue),
                                SizedBox(width: 3),
                                Text(
                                  'Pemesanan Anda',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PlnColors.blue),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Align(
                    alignment: Alignment.topCenter,
                    child: StatusBadge(label: _kinds[e.status]?.$1 ?? e.status, color: color),
                  ),
                  if (canOpen) const Icon(Icons.chevron_right, color: PlnColors.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
