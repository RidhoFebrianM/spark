import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/app_failure.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../auth/data/auth_repository.dart';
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
  final _destination = TextEditingController();
  final _notes = TextEditingController();
  late DateTime _startDay = todayInJakarta().add(const Duration(days: 1)), _endDay = _startDay;
  TimeOfDay _startTime = const TimeOfDay(hour: 7, minute: 0), _endTime = const TimeOfDay(hour: 17, minute: 0);
  final _members = <TripMember>[];
  bool _busy = false;

  static const _destinations = ['PLTU Tanjung Balai Karimun', 'UBP Kepri'];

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
    for (final c in [_purpose, _destination, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_members.isEmpty) return showSnack(context, 'Tambahkan minimal satu anggota dinas.');
    if (!_endUtc.isAfter(_startUtc)) return showSnack(context, 'Waktu kembali harus setelah waktu berangkat.');
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(tripsRepositoryProvider)
          .create(
            purpose: _purpose.text,
            destination: _destination.text,
            startUtc: _startUtc,
            endUtc: _endUtc,
            members: _members,
            notes: _notes.text,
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

  Future<void> _addAccounts() async {
    final picked = await showDialog<List<TripMember>>(
      context: context,
      builder: (_) => _ColleaguePicker(already: {for (final m in _members) ?m.profileId}),
    );
    if (picked != null && picked.isNotEmpty) setState(() => _members.addAll(picked));
  }

  Future<void> _addByName() async {
    final m = await showDialog<TripMember>(context: context, builder: (_) => const _NameDialog());
    if (m != null) setState(() => _members.add(m));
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
          TextFormField(
            controller: _destination,
            decoration: const InputDecoration(labelText: 'Tujuan *', prefixIcon: Icon(Icons.place_outlined)),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Tujuan wajib diisi.' : null,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final d in _destinations)
                ActionChip(label: Text(d), onPressed: () => setState(() => _destination.text = d)),
            ],
          ),
          const SizedBox(height: 8),
          _when('Berangkat', true),
          _when('Kembali', false),
          SectionTitle('Anggota dinas (${_members.length} orang)'),
          for (final (i, m) in _members.indexed)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(m.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  [
                    m.unit ?? m.position ?? '',
                    if (m.profileId == null) 'tanpa akun SPARK',
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                trailing: IconButton(
                  tooltip: 'Hapus anggota',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _members.removeAt(i)),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addAccounts,
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Pilih pegawai'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addByName,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Ketik nama'),
                ),
              ),
            ],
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

/// Multi-select from active SPARK accounts, with a name search.
class _ColleaguePicker extends ConsumerStatefulWidget {
  const _ColleaguePicker({required this.already});

  final Set<String> already;

  @override
  ConsumerState<_ColleaguePicker> createState() => _ColleaguePickerState();
}

class _ColleaguePickerState extends ConsumerState<_ColleaguePicker> {
  final _picked = <TripMember>[];
  String _q = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Pilih pegawai'),
    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    content: SizedBox(
      width: 400,
      height: 420,
      child: Column(
        children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Cari nama', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          Expanded(
            child: AsyncSection(
              value: ref.watch(colleaguesProvider),
              onRetry: () => ref.invalidate(colleaguesProvider),
              builder: (all) {
                final list = [
                  for (final c in all)
                    if (!widget.already.contains(c.profileId) && c.fullName.toLowerCase().contains(_q)) c,
                ];
                if (list.isEmpty) return const MessageView(icon: Icons.person_search, text: 'Tidak ada pegawai.');
                return ListView(
                  children: [
                    for (final c in list)
                      CheckboxListTile(
                        value: _picked.contains(c),
                        title: Text(c.fullName),
                        subtitle: c.unit == null ? null : Text(c.unit!),
                        onChanged: (on) => setState(() => on! ? _picked.add(c) : _picked.remove(c)),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: () => Navigator.pop(context, _picked), child: Text('Tambah (${_picked.length})')),
    ],
  );
}

/// For a member without a SPARK account.
class _NameDialog extends StatefulWidget {
  const _NameDialog();

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _position = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah anggota'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nama lengkap *'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Nama wajib diisi.' : null,
          ),
          TextFormField(
            controller: _position,
            decoration: const InputDecoration(labelText: 'Jabatan / unit (opsional)'),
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
          Navigator.pop(context, TripMember(fullName: _name.text.trim(), position: pos.isEmpty ? null : pos));
        },
        child: const Text('Tambah'),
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
            subtitle: m.position == null ? null : Text(m.position!),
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
