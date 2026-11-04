import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../data/rooms_repository.dart';
import '../domain/room_availability.dart';

typedef AvailabilityQuery = ({DateTime startUtc, DateTime endUtc, int? participants});

final availabilityProvider = FutureProvider.autoDispose.family<List<RoomAvailability>, AvailabilityQuery>(
  (ref, q) => ref
      .watch(roomsRepositoryProvider)
      .availability(startUtc: q.startUtc, endUtc: q.endUtc, participantCount: q.participants),
);

Color availabilityColor(AvailabilityStatus s) => switch (s) {
  AvailabilityStatus.available => PlnColors.success,
  AvailabilityStatus.pending => PlnColors.warning,
  AvailabilityStatus.booked => PlnColors.blue,
  AvailabilityStatus.maintenance => PlnColors.red,
  AvailabilityStatus.unavailable => PlnColors.neutral,
};

String hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Room availability for a date/time window (PRD 4.3). Times are Asia/Jakarta wall-clock.
class AvailabilityPanel extends ConsumerStatefulWidget {
  const AvailabilityPanel({super.key});

  @override
  ConsumerState<AvailabilityPanel> createState() => _AvailabilityPanelState();
}

class _AvailabilityPanelState extends ConsumerState<AvailabilityPanel> {
  DateTime _day = todayInJakarta();
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 0);
  final _participants = TextEditingController();
  late AvailabilityQuery _query = _buildQuery();

  @override
  void dispose() {
    _participants.dispose();
    super.dispose();
  }

  AvailabilityQuery _buildQuery() => (
    startUtc: jakartaToUtc(_day, _start.hour, _start.minute),
    endUtc: jakartaToUtc(_day, _end.hour, _end.minute),
    participants: int.tryParse(_participants.text),
  );

  void _search() => setState(() => _query = _buildQuery());

  // Date/time changes search right away; the button applies the participant count.
  void _set(VoidCallback change) => setState(() {
    change();
    _query = _buildQuery();
  });

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: todayInJakarta(),
      lastDate: todayInJakarta().add(const Duration(days: 365)),
    );
    if (picked != null) _set(() => _day = picked);
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(context: context, initialTime: isStart ? _start : _end);
    if (picked == null) return;
    int minutes(TimeOfDay t) => t.hour * 60 + t.minute;
    _set(() {
      if (isStart) {
        _start = picked;
        // Keep the window valid: push the end to one hour after a start that passed it.
        if (minutes(_end) <= minutes(picked)) {
          _end = picked.hour >= 23
              ? const TimeOfDay(hour: 23, minute: 59)
              : TimeOfDay(hour: picked.hour + 1, minute: picked.minute);
        }
      } else {
        _end = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rooms = ref.watch(availabilityProvider(_query));
    final today = todayInJakarta();
    final days = [for (var i = 0; i < 7; i++) today.add(Duration(days: i))];
    final pickedOther = !days.contains(_day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: PlnColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 66,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final d in days)
                      _DayChip(
                        top: d == today ? 'Hari ini' : DateFormat('EEE', 'id').format(d),
                        bottom: DateFormat('d MMM', 'id').format(d),
                        selected: d == _day,
                        onTap: () => _set(() => _day = d),
                      ),
                    _DayChip(
                      top: pickedOther ? DateFormat('EEE', 'id').format(_day) : 'Lainnya',
                      bottom: pickedOther ? DateFormat('d MMM', 'id').format(_day) : null,
                      icon: Icons.calendar_month_outlined,
                      selected: pickedOther,
                      onTap: _pickDay,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TimeTile(label: 'Mulai', time: hhmm(_start), onTap: () => _pickTime(true)),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward_rounded, size: 18, color: PlnColors.muted),
                  ),
                  Expanded(
                    child: _TimeTile(label: 'Selesai', time: hhmm(_end), onTap: () => _pickTime(false)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _participants,
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _search(),
                      decoration: InputDecoration(
                        labelText: 'Peserta (opsional)',
                        prefixIcon: const Icon(Icons.groups_outlined),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: PlnColors.border),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _search,
                    icon: const Icon(Icons.search),
                    label: const Text('Cek'),
                  ),
                ],
              ),
            ],
          ),
        ),
        AsyncSection(
          value: rooms,
          onRetry: () => ref.invalidate(availabilityProvider(_query)),
          builder: (list) {
            if (list.isEmpty) {
              return const MessageView(icon: Icons.meeting_room_outlined, text: 'Belum ada data ruangan.');
            }
            final free = list.where((r) => r.status == AvailabilityStatus.available).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                  child: Row(
                    children: [
                      Icon(
                        free > 0 ? Icons.check_circle : Icons.info_outline,
                        size: 18,
                        color: free > 0 ? PlnColors.success : PlnColors.warning,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$free dari ${list.length} ruang tersedia',
                        style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
                      ),
                      const Spacer(),
                      Text(
                        '${hhmm(_start)}–${hhmm(_end)} WIB',
                        style: const TextStyle(fontSize: 12, color: PlnColors.muted),
                      ),
                    ],
                  ),
                ),
                for (final r in list) RoomAvailabilityTile(room: r),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.top, this.bottom, this.icon, required this.selected, required this.onTap});

  final String top;
  final String? bottom;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : PlnColors.ink;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? PlnColors.blue : PlnColors.background,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              width: 74,
              padding: const EdgeInsets.all(6),
              alignment: Alignment.center,
              // Scale down rather than overflow with large system font sizes.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null && bottom == null) ...[Icon(icon, size: 20, color: fg), const SizedBox(height: 2)],
                    Text(
                      top,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: selected ? Colors.white.withValues(alpha: 0.85) : PlnColors.muted,
                      ),
                    ),
                    if (bottom != null)
                      Text(
                        bottom!,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg),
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

class _TimeTile extends StatelessWidget {
  const _TimeTile({required this.label, required this.time, required this.onTap});

  final String label;
  final String time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label $time',
    excludeSemantics: true,
    child: Material(
      color: PlnColors.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.schedule, size: 20, color: PlnColors.blue),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
                  Text(
                    time,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: PlnColors.ink),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class RoomAvailabilityTile extends StatelessWidget {
  const RoomAvailabilityTile({super.key, required this.room, this.selected = false, this.onTap, this.extra});

  final RoomAvailability room;
  final bool selected;
  final VoidCallback? onTap;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    final color = availabilityColor(room.status);
    final accent = selected ? PlnColors.blue : color;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? PlnColors.blue : PlnColors.border, width: selected ? 2 : 1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(selected ? Icons.radio_button_checked : room.status.icon, color: accent),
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
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.groups_outlined, size: 15, color: PlnColors.muted),
                          const SizedBox(width: 4),
                          Text(
                            '${room.minCapacity}–${room.maxCapacity} orang',
                            style: const TextStyle(fontSize: 13, color: PlnColors.muted),
                          ),
                        ],
                      ),
                      for (final line in [?room.reason, ?extra])
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(line, style: const TextStyle(fontSize: 12.5, color: PlnColors.muted)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Text label, not only color/icon (PRD 4.3).
                StatusBadge(label: room.status.label, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
