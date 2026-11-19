import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/app_failure.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../../attendance/attendance_section.dart';
import '../../auth/data/auth_repository.dart';
import '../../letters/letter_pdf.dart';
import '../../rooms/presentation/availability_page.dart' show hhmm;
import '../data/bookings_repository.dart';
import '../domain/booking.dart';

/// Booking detail (PRD 8.5) with the actions the current user may take; the server re-checks each one.
class BookingDetailPage extends ConsumerWidget {
  const BookingDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Detail Pemesanan')),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(bookingDetailProvider(id).future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AsyncSection(
            value: ref.watch(bookingDetailProvider(id)),
            onRetry: () => ref.invalidate(bookingDetailProvider(id)),
            builder: (d) => _DetailBody(detail: d),
          ),
        ],
      ),
    ),
  );
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({required this.detail});

  final BookingDetail detail;

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showSnack(context, success);
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        invalidateBookings(ref, widget.detail.booking.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final b = d.booking;
    final repo = ref.read(bookingsRepositoryProvider);
    final roles = ref.watch(currentProfileProvider).value?.roles ?? const <String>{};
    final isOwner = b.organizerId == ref.read(authRepositoryProvider).userId;
    final isAdmin = roles.contains('facility_admin') || roles.contains('super_admin');
    final canDecide =
        b.status == BookingStatus.pendingApproval && (roles.contains('approver') || roles.contains('super_admin'));
    // Admin marks a 'Diproses' item ready; null hides the button.
    VoidCallback? confirm(String kind, [String? itemId]) => isAdmin && b.status == BookingStatus.confirmed && !_busy
        ? () => _run(() => repo.confirmPrepItem(b.id, kind, itemId), 'Item dikonfirmasi siap.')
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(booking: b),
        if (b.status == BookingStatus.rejected && b.rejectionReason != null)
          _Notice(color: PlnColors.red, title: 'Alasan penolakan', text: b.rejectionReason!),
        if (b.status == BookingStatus.cancelled && b.cancellationReason != null)
          _Notice(color: PlnColors.neutral, title: 'Alasan pembatalan', text: b.cancellationReason!),
        const SectionTitle('Informasi rapat'),
        _InfoCard([
          ('Waktu', fmtRange(b.startAt, b.endAt)),
          ('Ruangan', b.roomName),
          (
            'Peserta',
            '${b.participantCount} orang · ${participantTypeLabels[b.participantType] ?? b.participantType} · '
                '${meetingModeLabels[b.meetingMode] ?? b.meetingMode}',
          ),
          ('Penyelenggara', b.organizerName ?? '-'),
          if (b.responsiblePerson != null) ('Penanggung jawab', b.responsiblePerson!),
          if (b.agenda != null) ('Agenda', b.agenda!),
          if (b.notes != null) ('Catatan', b.notes!),
        ]),
        const SectionTitle('Status persiapan'),
        Card(
          child: Column(
            children: [
              _PrepTile(
                icon: Icons.table_restaurant_outlined,
                title:
                    'Penataan: ${b.layoutType == null ? 'tidak diminta' : layoutLabels[b.layoutType] ?? b.layoutType}',
                subtitle: b.layoutNotes,
                status: b.layoutStatus,
                onConfirm: confirm('layout'),
              ),
              for (final f in d.facilities)
                _PrepTile(
                  icon: facilityIcons[f.type] ?? Icons.devices_other,
                  title: '${facilityLabels[f.type] ?? f.type} ×${f.quantity}',
                  subtitle: f.notes,
                  status: f.status,
                  onConfirm: confirm('facility', f.id),
                ),
              for (final c in d.catering)
                _PrepTile(
                  icon: Icons.restaurant_outlined,
                  title: '${d.cateringTitle(c)} ×${c.quantity}',
                  subtitle: ['Disajikan ${fmtTime(c.servingAt)} WIB', ?c.notes].join(' · '),
                  status: c.status,
                  onConfirm: confirm('catering', c.id),
                ),
              for (final t in d.transport)
                _PrepTile(
                  icon: Icons.directions_car_outlined,
                  title: 'Jemput ${t.guestName} (${t.guestCount})',
                  subtitle: [
                    '${fmtTime(t.pickupAt)} WIB dari ${t.pickupLocation}',
                    if (t.destination != null) 'ke ${t.destination}',
                    if (t.contact != null) 'Kontak: ${t.contact}',
                  ].join(' · '),
                  status: t.status,
                  onConfirm: confirm('transport', t.id),
                ),
            ],
          ),
        ),
        if (d.approvals.isNotEmpty) ...[
          const SectionTitle('Riwayat keputusan'),
          Card(
            child: Column(
              children: [
                for (final a in d.approvals)
                  ListTile(
                    leading: Icon(
                      a.approved ? Icons.check_circle : Icons.cancel,
                      color: a.approved ? PlnColors.success : PlnColors.red,
                    ),
                    title: Text('${a.approved ? 'Disetujui' : 'Ditolak'} oleh ${a.approverName}'),
                    subtitle: Text(['${fmtDate(a.createdAt)} ${fmtTime(a.createdAt)} WIB', ?a.reason].join('\n')),
                  ),
              ],
            ),
          ),
        ],
        // QR attendance exists only once the meeting is approved (client decision 2026-10-25).
        if ((isOwner || isAdmin) &&
            b.attendanceToken != null &&
            (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed))
          AttendanceSection(detail: d),
        if (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed)
          LetterButton(
            onPressed: () => downloadLetter(
              context,
              'bukti-pemesanan-ruang_${b.code}.pdf',
              (logo) => buildLetterPdf(
                logo: logo,
                title: 'BUKTI PEMESANAN RUANG RAPAT',
                code: b.code,
                intro: 'Telah disetujui penggunaan ruang rapat dengan rincian sebagai berikut:',
                rows: [
                  ('Acara', b.title),
                  ('Ruang', b.roomName),
                  ('Hari / tanggal', fmtDate(b.startAt)),
                  ('Waktu', '${fmtTime(b.startAt)} - ${fmtTime(b.endAt)} WIB'),
                  ('Jumlah peserta', '${b.participantCount} orang'),
                  ('Penanggung jawab', b.responsiblePerson),
                  ('Catatan', b.notes),
                ],
                requester: b.organizerName ?? '-',
                approver: d.approvals.where((a) => a.approved).lastOrNull?.approverName,
                approvedAt: d.approvals.where((a) => a.approved).lastOrNull?.createdAt,
              ),
            ),
          ),
        const SizedBox(height: 16),
        if (canDecide)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: PlnColors.red),
                  onPressed: _busy
                      ? null
                      : () async {
                          final reason = await askReason(
                            context,
                            title: 'Tolak pengajuan',
                            confirmLabel: 'Tolak',
                            required: true,
                          );
                          if (reason != null) {
                            await _run(() => repo.reject(b.id, reason), 'Pengajuan ditolak.');
                          }
                        },
                  icon: const Icon(Icons.close),
                  label: const Text('Tolak'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _run(() => repo.approve(b.id), 'Pengajuan disetujui.'),
                  icon: const Icon(Icons.check),
                  label: const Text('Setujui'),
                ),
              ),
            ],
          ),
        if ((isOwner || isAdmin) && b.status.isActive) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final w = await showDialog<_Window>(
                      context: context,
                      builder: (_) => _RescheduleDialog(startUtc: b.startAt, endUtc: b.endAt),
                    );
                    if (w != null) {
                      await _run(() => repo.reschedule(b.id, w.startUtc, w.endUtc), 'Jadwal berhasil diubah.');
                    }
                  },
            icon: const Icon(Icons.edit_calendar_outlined),
            label: const Text('Ubah jadwal'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final reason = await askReason(
                      context,
                      title: 'Batalkan pemesanan',
                      confirmLabel: 'Batalkan',
                      required: !isOwner,
                    );
                    if (reason != null) {
                      await _run(() => repo.cancel(b.id, reason.isEmpty ? null : reason), 'Pemesanan dibatalkan.');
                    }
                  },
            icon: const Icon(Icons.event_busy),
            label: const Text('Batalkan pemesanan'),
          ),
        ],
      ],
    );
  }
}

typedef _Window = ({DateTime startUtc, DateTime endUtc});

/// New date/time in WIB for the same room. A conflict or policy violation comes back from the server.
class _RescheduleDialog extends StatefulWidget {
  const _RescheduleDialog({required this.startUtc, required this.endUtc});

  final DateTime startUtc;
  final DateTime endUtc;

  @override
  State<_RescheduleDialog> createState() => _RescheduleDialogState();
}

class _RescheduleDialogState extends State<_RescheduleDialog> {
  late final _s = utcToJakarta(widget.startUtc), _e = utcToJakarta(widget.endUtc);
  late DateTime _day = DateTime(_s.year, _s.month, _s.day);
  late TimeOfDay _start = TimeOfDay(hour: _s.hour, minute: _s.minute);
  late TimeOfDay _end = TimeOfDay(hour: _e.hour, minute: _e.minute);

  Future<void> _pickTime(TimeOfDay current, void Function(TimeOfDay) set) async {
    final t = await showTimePicker(context: context, initialTime: current);
    if (t != null) setState(() => set(t));
  }

  @override
  Widget build(BuildContext context) {
    final startUtc = jakartaToUtc(_day, _start.hour, _start.minute);
    final endUtc = jakartaToUtc(_day, _end.hour, _end.minute);
    final changed = startUtc != widget.startUtc || endUtc != widget.endUtc;
    final valid = endUtc.isAfter(startUtc) && startUtc.isAfter(DateTime.now().toUtc());
    return AlertDialog(
      title: const Text('Ubah jadwal'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tanggal'),
            trailing: Text(fmtDate(startUtc)),
            onTap: () async {
              final today = todayInJakarta();
              final d = await showDatePicker(
                context: context,
                initialDate: _day.isBefore(today) ? today : _day,
                firstDate: today,
                lastDate: today.add(const Duration(days: 365)),
              );
              if (d != null) setState(() => _day = d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mulai'),
            trailing: Text('${hhmm(_start)} WIB'),
            onTap: () => _pickTime(_start, (t) => _start = t),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Selesai'),
            trailing: Text('${hhmm(_end)} WIB'),
            onTap: () => _pickTime(_end, (t) => _end = t),
          ),
          if (!valid)
            Text(
              endUtc.isAfter(startUtc) ? 'Waktu mulai sudah lewat.' : 'Waktu selesai harus setelah waktu mulai.',
              style: const TextStyle(color: PlnColors.red),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: valid && changed ? () => Navigator.pop(context, (startUtc: startUtc, endUtc: endUtc)) : null,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [PlnColors.navy, PlnColors.blue]),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          booking.code,
          style: const TextStyle(color: PlnColors.yellow, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          booking.title,
          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(booking.status.icon, size: 16, color: booking.status.color),
              const SizedBox(width: 4),
              Text(
                booking.status.label,
                style: TextStyle(color: booking.status.color, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.color, required this.title, required this.text});

  final Color color;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      border: Border.all(color: color.withValues(alpha: 0.4)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(text),
      ],
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.rows);

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 120,
                    child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ),
                  Expanded(
                    child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _PrepTile extends StatelessWidget {
  const _PrepTile({required this.icon, required this.title, required this.status, this.subtitle, this.onConfirm});

  final IconData icon;
  final String title;
  final String? subtitle;
  final PrepStatus status;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null || subtitle!.isEmpty ? null : Text(subtitle!),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusBadge(label: status.label, color: status.color),
        if (status == PrepStatus.inProgress && onConfirm != null)
          IconButton(
            tooltip: 'Konfirmasi siap',
            color: PlnColors.success,
            onPressed: onConfirm,
            icon: const Icon(Icons.check_circle_outline),
          ),
      ],
    ),
  );
}
