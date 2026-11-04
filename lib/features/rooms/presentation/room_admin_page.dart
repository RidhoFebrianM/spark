import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/app_failure.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../../bookings/domain/booking.dart';
import '../data/rooms_repository.dart';
import '../domain/room.dart';
import 'availability_page.dart';

/// Facility admin: every room, including inactive ones (PRD 2.2, REQ-ROOM-003..007).
class RoomAdminListPage extends ConsumerWidget {
  const RoomAdminListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Kelola Ruangan')),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(adminRoomsProvider.future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AsyncSection(
            value: ref.watch(adminRoomsProvider),
            onRetry: () => ref.invalidate(adminRoomsProvider),
            builder: (rooms) => rooms.isEmpty
                ? const MessageView(icon: Icons.meeting_room_outlined, text: 'Belum ada ruangan.')
                : Column(
                    children: [
                      for (final r in rooms)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.meeting_room_outlined),
                            title: Text(r.name),
                            subtitle: Text(
                              '${r.code} · ${r.minCapacity}–${r.maxCapacity} orang · '
                              '${_hhmm(r.openHour)}–${_hhmm(r.closeHour)} WIB',
                            ),
                            trailing: r.isActive
                                ? const Icon(Icons.chevron_right)
                                : const StatusBadge(label: 'Nonaktif', color: PlnColors.neutral, icon: Icons.block),
                            onTap: () => context.push('/admin/ruangan/${r.id}'),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
}

TimeOfDay _time(double hour) => TimeOfDay(hour: hour.floor(), minute: ((hour - hour.floor()) * 60).round());
String _hhmm(double hour) => hhmm(_time(hour));

class RoomEditPage extends ConsumerWidget {
  const RoomEditPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(adminRoomsProvider);
    final room = rooms.value?.where((r) => r.id == id).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(room?.name ?? 'Ruangan')),
      body: room != null
          ? _RoomForm(key: ValueKey(room), room: room)
          : AsyncSection(
              value: rooms,
              onRetry: () => ref.invalidate(adminRoomsProvider),
              builder: (_) => const MessageView(icon: Icons.search_off, text: 'Ruangan tidak ditemukan.'),
            ),
    );
  }
}

class _RoomForm extends ConsumerStatefulWidget {
  const _RoomForm({super.key, required this.room});

  final Room room;

  @override
  ConsumerState<_RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends ConsumerState<_RoomForm> {
  late final _minCap = TextEditingController(text: '${widget.room.minCapacity}');
  late final _maxCap = TextEditingController(text: '${widget.room.maxCapacity}');
  late final _setup = TextEditingController(text: '${widget.room.setupBufferMinutes}');
  late final _cleanup = TextEditingController(text: '${widget.room.cleanupBufferMinutes}');
  late TimeOfDay _open = _time(widget.room.openHour);
  late TimeOfDay _close = _time(widget.room.closeHour);
  late final _layouts = {...widget.room.allowedLayouts};
  late final _features = {...widget.room.features};
  late bool _active = widget.room.isActive;
  late bool _concurrent = widget.room.allowConcurrentChildren;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_minCap, _maxCap, _setup, _cleanup]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final min = int.tryParse(_minCap.text), max = int.tryParse(_maxCap.text);
    final setup = int.tryParse(_setup.text), cleanup = int.tryParse(_cleanup.text);
    final error = roomFormError(
      minCapacity: min,
      maxCapacity: max,
      openMinutes: _open.hour * 60 + _open.minute,
      closeMinutes: _close.hour * 60 + _close.minute,
      setupBuffer: setup,
      cleanupBuffer: cleanup,
    );
    if (error != null) return showSnack(context, error);

    setState(() => _busy = true);
    final repo = ref.read(roomsRepositoryProvider);
    try {
      await repo.updateRoom(widget.room.id, {
        'min_capacity': min,
        'max_capacity': max,
        'open_time': hhmm(_open),
        'close_time': hhmm(_close),
        'setup_buffer_minutes': setup,
        'cleanup_buffer_minutes': cleanup,
        'allowed_layouts': [
          for (final l in layoutLabels.keys)
            if (_layouts.contains(l)) l,
        ],
        'is_active': _active,
        if (widget.room.configurationType == 'full') 'allow_concurrent_children': _concurrent,
      });
      await repo.setFeatures(widget.room.id, _features);
      if (mounted) showSnack(context, 'Perubahan ruangan disimpan.');
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
      ref.invalidate(adminRoomsProvider);
      ref.invalidate(roomsProvider);
    }
  }

  Widget _number(TextEditingController c, String label) => Expanded(
    child: TextField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _timeField(String label, TimeOfDay value, void Function(TimeOfDay) set) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showTimePicker(context: context, initialTime: value);
        if (picked != null) setState(() => set(picked));
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.schedule)),
        child: Text('${hhmm(value)} WIB'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    const gap = SizedBox(width: 12, height: 12);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${room.code}${room.location != null ? ' · ${room.location}' : ''}'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ruangan aktif'),
          subtitle: const Text('Ruangan nonaktif tidak bisa dipesan.'),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        const SectionTitle('Kapasitas'),
        Row(children: [_number(_minCap, 'Minimum'), gap, _number(_maxCap, 'Maksimum')]),
        const SectionTitle('Jam operasional'),
        Row(
          children: [_timeField('Buka', _open, (t) => _open = t), gap, _timeField('Tutup', _close, (t) => _close = t)],
        ),
        const SectionTitle('Buffer (menit)'),
        Row(children: [_number(_setup, 'Persiapan'), gap, _number(_cleanup, 'Pembersihan')]),
        const SectionTitle('Layout yang diizinkan'),
        Wrap(
          spacing: 8,
          children: [
            for (final e in layoutLabels.entries)
              FilterChip(
                label: Text(e.value),
                selected: _layouts.contains(e.key),
                onSelected: (v) => setState(() => v ? _layouts.add(e.key) : _layouts.remove(e.key)),
              ),
          ],
        ),
        const SectionTitle('Fasilitas'),
        for (final e in facilityLabels.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(facilityIcons[e.key]),
            title: Text(e.value),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Kurangi ${e.value}',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: (_features[e.key] ?? 0) == 0
                      ? null
                      : () => setState(() => _features[e.key] = _features[e.key]! - 1),
                ),
                SizedBox(width: 24, child: Text('${_features[e.key] ?? 0}', textAlign: TextAlign.center)),
                IconButton(
                  tooltip: 'Tambah ${e.value}',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => setState(() => _features[e.key] = (_features[e.key] ?? 0) + 1),
                ),
              ],
            ),
          ),
        if (room.configurationType == 'full')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Partisi boleh dipakai bersamaan'),
            subtitle: const Text('Jika aktif, ruang partisi A dan B dapat dipesan pada waktu yang sama.'),
            value: _concurrent,
            onChanged: (v) => setState(() => _concurrent = v),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined),
          label: const Text('Simpan perubahan'),
        ),
        _Closures(roomId: room.id),
      ],
    );
  }
}

/// Maintenance / closures; the backend rejects one that overlaps an existing booking (CONFLICT).
class _Closures extends ConsumerWidget {
  const _Closures({required this.roomId});

  final String roomId;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() action, String success) async {
    try {
      await action();
      if (context.mounted) showSnack(context, success);
    } on AppFailure catch (e) {
      if (context.mounted) showSnack(context, e.message);
    } finally {
      ref.invalidate(roomClosuresProvider(roomId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(roomsRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Penutupan / maintenance',
          trailing: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Tambah'),
            onPressed: () async {
              final c = await showDialog<_ClosureInput>(context: context, builder: (_) => const _ClosureDialog());
              if (c == null || !context.mounted) return;
              await _run(
                context,
                ref,
                () => repo.addClosure(roomId, c.startUtc, c.endUtc, c.reason),
                'Penutupan ruangan ditambahkan.',
              );
            },
          ),
        ),
        AsyncSection(
          value: ref.watch(roomClosuresProvider(roomId)),
          onRetry: () => ref.invalidate(roomClosuresProvider(roomId)),
          builder: (list) => list.isEmpty
              ? const MessageView(icon: Icons.event_available, text: 'Tidak ada penutupan terjadwal.')
              : Column(
                  children: [
                    for (final c in list)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.build_outlined, color: PlnColors.red),
                          title: Text(c.reason),
                          subtitle: Text(
                            '${fmtDate(c.startAt)} ${fmtTime(c.startAt)} – '
                            '${fmtDate(c.endAt)} ${fmtTime(c.endAt)} WIB',
                          ),
                          trailing: IconButton(
                            tooltip: 'Hapus penutupan',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Hapus penutupan?'),
                                  content: const Text('Ruangan akan kembali bisa dipesan pada waktu tersebut.'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(context, true),
                                      child: const Text('Hapus'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true && context.mounted) {
                                await _run(context, ref, () => repo.deleteClosure(c.id), 'Penutupan dihapus.');
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

typedef _ClosureInput = ({DateTime startUtc, DateTime endUtc, String reason});

class _ClosureDialog extends StatefulWidget {
  const _ClosureDialog();

  @override
  State<_ClosureDialog> createState() => _ClosureDialogState();
}

class _ClosureDialogState extends State<_ClosureDialog> {
  final _reason = TextEditingController();
  DateTime _startDay = todayInJakarta(), _endDay = todayInJakarta();
  TimeOfDay _start = const TimeOfDay(hour: 8, minute: 0), _end = const TimeOfDay(hour: 17, minute: 0);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Widget _tile(String label, String value, Future<void> Function() pick) =>
      ListTile(contentPadding: EdgeInsets.zero, title: Text(label), trailing: Text(value), onTap: pick);

  Future<void> _pickDay(DateTime current, void Function(DateTime) set) async {
    final today = todayInJakarta();
    final d = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => set(d));
  }

  Future<void> _pickTime(TimeOfDay current, void Function(TimeOfDay) set) async {
    final t = await showTimePicker(context: context, initialTime: current);
    if (t != null) setState(() => set(t));
  }

  @override
  Widget build(BuildContext context) {
    final startUtc = jakartaToUtc(_startDay, _start.hour, _start.minute);
    final endUtc = jakartaToUtc(_endDay, _end.hour, _end.minute);
    final valid = endUtc.isAfter(startUtc) && _reason.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('Tambah penutupan'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _tile('Mulai', fmtDate(startUtc), () => _pickDay(_startDay, (d) => _startDay = d)),
            _tile('Jam mulai', '${hhmm(_start)} WIB', () => _pickTime(_start, (t) => _start = t)),
            _tile('Selesai', fmtDate(endUtc), () => _pickDay(_endDay, (d) => _endDay = d)),
            _tile('Jam selesai', '${hhmm(_end)} WIB', () => _pickTime(_end, (t) => _end = t)),
            if (!endUtc.isAfter(startUtc))
              const Text('Waktu selesai harus setelah waktu mulai.', style: TextStyle(color: PlnColors.red)),
            TextField(
              controller: _reason,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Alasan (wajib)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, (startUtc: startUtc, endUtc: endUtc, reason: _reason.text.trim()))
              : null,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
