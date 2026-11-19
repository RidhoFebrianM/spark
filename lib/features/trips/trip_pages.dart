import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/app_failure.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../auth/data/auth_repository.dart';
import '../letters/letter_pdf.dart';
import '../bookings/domain/booking.dart' show BookingStatus;
import '../rooms/presentation/availability_page.dart' show hhmm;
import '../vehicles/vehicles.dart' show fmtTrip;
import 'trips.dart';

/// One trip in a list; tapping opens its detail.
class TripTile extends StatelessWidget {
  const TripTile({super.key, required this.trip, this.showOrganizer = false});

  final OfficialTrip trip;
  final bool showOrganizer;

  @override
  Widget build(BuildContext context) {
    final t = trip;
    return Card(
      child: ListTile(
        onTap: () => context.push('/dinas/${t.id}'),
        leading: Icon(Icons.luggage_outlined, color: t.status.color),
        title: Text(t.destination, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fmtTrip(t.startAt, t.endAt)),
            Text(
              ['${t.members.length} orang', if (showOrganizer && t.organizerName != null) t.organizerName!].join(' · '),
            ),
            const SizedBox(height: 6),
            StatusBadge(label: t.status.label, color: t.status.color, icon: t.status.icon),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

/// "Dinas": trips I filed or am listed in.
class TripsPage extends ConsumerWidget {
  const TripsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now().toUtc();
    return Scaffold(
      appBar: AppBar(title: const Text('Perjalanan Dinas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/dinas/ajukan'),
        icon: const Icon(Icons.add),
        label: const Text('Ajukan Dinas', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myTripsProvider.future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            AsyncSection(
              value: ref.watch(myTripsProvider),
              onRetry: () => ref.invalidate(myTripsProvider),
              builder: (list) {
                if (list.isEmpty) {
                  return const MessageView(icon: Icons.luggage_outlined, text: 'Belum ada perjalanan dinas.');
                }
                final active = [
                  for (final t in list)
                    if (t.status.isActive && t.endAt.isAfter(now)) t,
                ]..sort((a, b) => a.startAt.compareTo(b.startAt));
                final history = [
                  for (final t in list)
                    if (!active.contains(t)) t,
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (active.isNotEmpty) ...[
                      const SectionTitle('Aktif'),
                      for (final t in active) TripTile(trip: t, showOrganizer: true),
                    ],
                    if (history.isNotEmpty) ...[
                      const SectionTitle('Riwayat'),
                      for (final t in history) TripTile(trip: t, showOrganizer: true),
                    ],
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

/// One form for the whole group: the filer starts as the first member and adds the rest.
class TripFormPage extends ConsumerStatefulWidget {
  const TripFormPage({super.key});

  @override
  ConsumerState<TripFormPage> createState() => _TripFormPageState();
}

class _TripFormPageState extends ConsumerState<TripFormPage> {
  final _form = GlobalKey<FormState>();
  final _purpose = TextEditingController();
  final _notes = TextEditingController();
  String? _destination, _pickup;
  bool _needPickup = false;
  late DateTime _startDay = todayInJakarta().add(const Duration(days: 1)), _endDay = _startDay;
  TimeOfDay _startTime = const TimeOfDay(hour: 7, minute: 0), _endTime = const TimeOfDay(hour: 17, minute: 0);
  final _members = <TripMember>[];
  bool _busy = false;

  // shortcut: fixed lists in the app; move to a DB table if admins need to edit them.
  static const _destinations = ['PLTU Tanjung Balai Karimun', 'UBP Kepri'];
  static const _harbors = ['Pelabuhan Tanjung Balai Karimun', 'Pelabuhan Sri Bintan Pura', 'Pelabuhan Tanjung Uban'];

  DateTime get _startUtc => jakartaToUtc(_startDay, _startTime.hour, _startTime.minute);
  DateTime get _endUtc => jakartaToUtc(_endDay, _endTime.hour, _endTime.minute);

  @override
  void initState() {
    super.initState();
    final uid = ref.read(authRepositoryProvider).userId;
    final me = ref.read(currentProfileProvider).value;
    if (uid != null && me != null) _members.add(TripMember(profileId: uid, fullName: me.fullName));
  }

  @override
  void dispose() {
    for (final c in [_purpose, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_members.isEmpty) return showSnack(context, 'Tambahkan minimal satu anggota dinas.');
    final uid = ref.read(authRepositoryProvider).userId;
    if (_members.any((m) => m.profileId == uid && m.phone == null)) {
      return showSnack(context, 'Isi nomor HP Anda dulu (ketuk nama Anda).');
    }
    if (!_endUtc.isAfter(_startUtc)) return showSnack(context, 'Waktu kembali harus setelah waktu berangkat.');
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(tripsRepositoryProvider)
          .create(
            purpose: _purpose.text,
            destination: _destination!,
            startUtc: _startUtc,
            endUtc: _endUtc,
            members: _members,
            notes: _notes.text,
            pickupLocation: _needPickup ? _pickup : null,
          );
      invalidateTrips(ref);
      if (mounted) context.pushReplacement('/dinas/$id');
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDay(bool start) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: start ? _startDay : _endDay,
      firstDate: start ? todayInJakarta() : _startDay,
      lastDate: todayInJakarta().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      start ? _startDay = picked : _endDay = picked;
      if (_endDay.isBefore(_startDay)) _endDay = _startDay;
    });
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _startTime : _endTime);
    if (picked != null) setState(() => start ? _startTime = picked : _endTime = picked);
  }

  /// Adds a member, or edits member [index] (e.g. to fill the filer's own phone number).
  Future<void> _editMember([int? index]) async {
    final m = await showDialog<TripMember>(
      context: context,
      builder: (_) => _NameDialog(initial: index == null ? null : _members[index]),
    );
    if (m != null) setState(() => index == null ? _members.add(m) : _members[index] = m);
  }

  Widget _when(String label, bool start) {
    final day = start ? _startDay : _endDay;
    final time = start ? _startTime : _endTime;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
            subtitle: Text(
              DateFormat('EEE, d MMM y', 'id').format(day),
              style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
            ),
            onTap: () => _pickDay(start),
          ),
        ),
        Expanded(
          flex: 2,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: const Text('Jam', style: TextStyle(fontSize: 12, color: PlnColors.muted)),
            subtitle: Text(
              '${hhmm(time)} WIB',
              style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
            ),
            onTap: () => _pickTime(start),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ajukan Dinas')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _purpose,
            decoration: const InputDecoration(labelText: 'Keperluan dinas *', prefixIcon: Icon(Icons.work_outline)),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Keperluan wajib diisi.' : null,
          ),
          DropdownButtonFormField<String>(
            initialValue: _destination,
            decoration: const InputDecoration(labelText: 'Tujuan *', prefixIcon: Icon(Icons.place_outlined)),
            items: [for (final d in _destinations) DropdownMenuItem(value: d, child: Text(d))],
            onChanged: (v) => setState(() => _destination = v),
            validator: (v) => v == null ? 'Pilih tujuan.' : null,
          ),
          const SizedBox(height: 8),
          _when('Berangkat', true),
          _when('Kembali', false),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.directions_car_outlined),
            title: const Text('Perlu penjemputan'),
            subtitle: const Text('Rombongan dijemput pada jam berangkat'),
            value: _needPickup,
            onChanged: (v) => setState(() => _needPickup = v),
          ),
          if (_needPickup)
            DropdownButtonFormField<String>(
              initialValue: _pickup,
              decoration: const InputDecoration(
                labelText: 'Lokasi penjemputan *',
                prefixIcon: Icon(Icons.hail_outlined),
              ),
              isExpanded: true,
              items: [for (final h in _harbors) DropdownMenuItem(value: h, child: Text(h))],
              onChanged: (v) => setState(() => _pickup = v),
              validator: (v) => v == null ? 'Pilih lokasi penjemputan.' : null,
            ),
          SectionTitle('Anggota dinas (${_members.length} orang)'),
          for (final (i, m) in _members.indexed)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                onTap: () => _editMember(i),
                title: Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [
                    if (m.position != null) m.position!,
                    if (m.phone != null) m.phone!,
                    if (m.phone == null && m.profileId != null) 'Nomor HP Anda wajib diisi, ketuk untuk mengisi',
                  ].join(' · '),
                  style: m.phone == null && m.profileId != null ? const TextStyle(color: PlnColors.red) : null,
                ),
                trailing: IconButton(
                  tooltip: 'Hapus anggota',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _members.removeAt(i)),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _editMember,
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Tambah anggota'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Catatan (opsional)', alignLabelWithHint: true),
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || _members.isEmpty ? null : _submit,
            icon: const Icon(Icons.send),
            label: const Text('Kirim pengajuan'),
          ),
        ],
      ),
    ),
  );
}

/// Members are typed in by the filer; not everyone has a SPARK account.
class _NameDialog extends StatefulWidget {
  const _NameDialog({this.initial});

  final TripMember? initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.fullName);
  late final _position = TextEditingController(text: widget.initial?.position);
  late final _phone = TextEditingController(text: widget.initial?.phone);

  @override
  void dispose() {
    _name.dispose();
    _position.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Tambah anggota' : 'Ubah anggota'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          TextFormField(
            controller: _name,
            // An account member's name comes from their profile on the server, so it isn't editable.
            enabled: widget.initial?.profileId == null,
            autofocus: widget.initial == null,
            decoration: const InputDecoration(labelText: 'Nama lengkap *'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Nama wajib diisi.' : null,
          ),
          TextFormField(
            controller: _position,
            decoration: const InputDecoration(labelText: 'Jabatan / unit (opsional)'),
          ),
          TextFormField(
            controller: _phone,
            autofocus: widget.initial != null,
            keyboardType: TextInputType.phone,
            // Only the filer (the one account member) must give a number.
            decoration: InputDecoration(
              labelText: widget.initial?.profileId != null ? 'Nomor HP *' : 'Nomor HP (opsional)',
              hintText: '08xxxxxxxxxx',
            ),
            validator: (v) {
              final p = normalizePhone(v ?? '');
              if (p.isEmpty) return widget.initial?.profileId != null ? 'Nomor HP Anda wajib diisi.' : null;
              return RegExp(r'^\+?[0-9]{8,15}$').hasMatch(p) ? null : 'Nomor HP tidak valid (8–15 angka).';
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          final pos = _position.text.trim();
          Navigator.pop(
            context,
            TripMember(
              profileId: widget.initial?.profileId,
              fullName: _name.text.trim(),
              position: pos.isEmpty ? null : pos,
              phone: normalizePhone(_phone.text).isEmpty ? null : normalizePhone(_phone.text),
            ),
          );
        },
        child: Text(widget.initial == null ? 'Tambah' : 'Simpan'),
      ),
    ],
  );
}

class TripDetailPage extends ConsumerStatefulWidget {
  const TripDetailPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<TripDetailPage> createState() => _TripDetailPageState();
}

class _TripDetailPageState extends ConsumerState<TripDetailPage> {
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
        invalidateTrips(ref, widget.id);
      }
    }
  }

  Widget _row(IconData icon, String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: PlnColors.blue),
    title: Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
    subtitle: Text(value, style: const TextStyle(fontSize: 15, color: PlnColors.ink)),
  );

  Widget _body(OfficialTrip t) {
    final repo = ref.read(tripsRepositoryProvider);
    final roles = ref.watch(currentProfileProvider).value?.roles ?? const <String>{};
    final isOwner = t.organizerId == ref.read(authRepositoryProvider).userId;
    final isAdmin = roles.contains('approver') || roles.contains('super_admin');
    final canDecide = t.status == BookingStatus.pendingApproval && isAdmin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t.code,
                style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.muted),
              ),
            ),
            StatusBadge(label: t.status.label, color: t.status.color, icon: t.status.icon),
          ],
        ),
        const SizedBox(height: 8),
        _row(Icons.place_outlined, 'Tujuan', t.destination),
        _row(Icons.work_outline, 'Keperluan', t.purpose),
        _row(Icons.schedule, 'Waktu', fmtTrip(t.startAt, t.endAt)),
        _row(
          Icons.directions_car_outlined,
          'Penjemputan',
          t.pickupLocation == null ? 'Tidak perlu dijemput' : '${t.pickupLocation!} · ${fmtTime(t.startAt)} WIB',
        ),
        if (t.organizerName != null) _row(Icons.person_outline, 'Diajukan oleh', t.organizerName!),
        if (t.notes != null) _row(Icons.notes, 'Catatan', t.notes!),
        if (t.rejectionReason != null) _row(Icons.cancel_outlined, 'Alasan penolakan', t.rejectionReason!),
        if (t.cancellationReason != null) _row(Icons.block, 'Alasan pembatalan', t.cancellationReason!),
        SectionTitle('Anggota (${t.members.length} orang)'),
        for (final (i, m) in t.members.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
            title: Text(m.fullName),
            subtitle: m.position == null && m.phone == null
                ? null
                : Text([if (m.position != null) m.position!, if (m.phone != null) m.phone!].join(' · ')),
          ),
        if (t.status == BookingStatus.confirmed || t.status == BookingStatus.completed)
          LetterButton(
            onPressed: () => downloadLetter(
              context,
              'surat-tugas_${t.code}.pdf',
              (logo) => buildLetterPdf(
                logo: logo,
                title: 'SURAT TUGAS PERJALANAN DINAS',
                code: t.code,
                intro: 'Menugaskan pegawai yang namanya tercantum di bawah ini untuk melaksanakan perjalanan dinas:',
                rows: [
                  ('Tujuan', t.destination),
                  ('Keperluan', t.purpose),
                  ('Berangkat', '${fmtDate(t.startAt)} ${fmtTime(t.startAt)} WIB'),
                  ('Kembali', '${fmtDate(t.endAt)} ${fmtTime(t.endAt)} WIB'),
                  ('Penjemputan', t.pickupLocation ?? 'Tidak perlu dijemput'),
                  ('Catatan', t.notes),
                ],
                members: [
                  for (final m in t.members) [m.fullName, m.position ?? '-'],
                ],
                requester: t.organizerName ?? '-',
                approver: t.approverName,
                approvedAt: t.approvedAt,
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
                          if (reason != null) await _run(() => repo.reject(t.id, reason), 'Pengajuan ditolak.');
                        },
                  icon: const Icon(Icons.close),
                  label: const Text('Tolak'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _run(() => repo.approve(t.id), 'Pengajuan disetujui.'),
                  icon: const Icon(Icons.check),
                  label: const Text('Setujui'),
                ),
              ),
            ],
          ),
        if ((isOwner || isAdmin) && t.status.isActive) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    final reason = await askReason(
                      context,
                      title: 'Batalkan pengajuan dinas',
                      confirmLabel: 'Batalkan',
                      required: !isOwner,
                    );
                    if (reason != null) {
                      await _run(() => repo.cancel(t.id, reason.isEmpty ? null : reason), 'Pengajuan dibatalkan.');
                    }
                  },
            icon: const Icon(Icons.event_busy),
            label: const Text('Batalkan pengajuan'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail Perjalanan Dinas')),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(tripProvider(widget.id).future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AsyncSection(
            value: ref.watch(tripProvider(widget.id)),
            onRetry: () => ref.invalidate(tripProvider(widget.id)),
            builder: _body,
          ),
        ],
      ),
    ),
  );
}
