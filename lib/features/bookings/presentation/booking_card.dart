import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../domain/booking.dart';

/// Booking summary: date block tinted by status, then title, time, room and status.
class BookingCard extends StatelessWidget {
  const BookingCard({super.key, required this.booking, this.showOrganizer = false});

  final Booking booking;
  final bool showOrganizer;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final day = utcToJakarta(b.startAt);
    final color = b.status.color;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/booking/${b.id}'),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: PlnColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('EEE', 'id').format(day),
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
                      ),
                      Text(
                        '${day.day}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: PlnColors.ink,
                          height: 1.15,
                        ),
                      ),
                      Text(
                        DateFormat('MMM', 'id').format(day),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PlnColors.muted),
                      ),
                    ],
                  ),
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
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PlnColors.ink),
                          ),
                        ],
                      ),
                      _line(Icons.meeting_room_outlined, b.roomName),
                      _line(Icons.groups_outlined, '${b.participantCount} peserta · ${b.code}'),
                      if (showOrganizer && b.organizerName != null) _line(Icons.person_outline, b.organizerName!),
                      const SizedBox(height: 8),
                      StatusBadge(label: b.status.label, color: color, icon: b.status.icon),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: PlnColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(icon, size: 15, color: PlnColors.muted),
        const SizedBox(width: 5),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, color: PlnColors.muted)),
        ),
      ],
    ),
  );
}
