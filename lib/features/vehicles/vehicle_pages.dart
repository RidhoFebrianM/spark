import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'vehicles.dart';

/// One car booking in a list; tapping opens its detail.
class VehicleBookingTile extends StatelessWidget {
  const VehicleBookingTile({super.key, required this.booking, this.showOrganizer = false});

  final VehicleBooking booking;
  final bool showOrganizer;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Card(
      child: ListTile(
        onTap: () => context.push('/mobil/${b.id}'),
        leading: Icon(Icons.directions_car_outlined, color: b.status.color),
        title: Text(b.destination, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(fmtTrip(b.startAt, b.endAt)),
            Text(
              [
                '${b.vehicleName} · ${b.plateNumber}',
                if (showOrganizer && b.organizerName != null) b.organizerName!,
              ].join(' · '),
            ),
            const SizedBox(height: 6),
            StatusBadge(label: b.status.label, color: b.status.color, icon: b.status.icon),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

/// "Pemesanan Mobil": the user's own car bookings.
class VehicleBookingsPage extends ConsumerWidget {
  const VehicleBookingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now().toUtc();
    return Scaffold(
      appBar: AppBar(title: const Text('Pemesanan Mobil')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/mobil/pesan'),
        icon: const Icon(Icons.add),
        label: const Text('Pesan Mobil', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myVehicleBookingsProvider.future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            AsyncSection(
              value: ref.watch(myVehicleBookingsProvider),
              onRetry: () => ref.invalidate(myVehicleBookingsProvider),
              builder: (list) {
                if (list.isEmpty) {
                  return const MessageView(icon: Icons.directions_car_outlined, text: 'Belum ada pemesanan mobil.');
                }
                final active = [
                  for (final b in list)
                    if (b.status.isActive && b.endAt.isAfter(now)) b,
                ]..sort((a, b) => a.startAt.compareTo(b.startAt));
                final history = [
                  for (final b in list)
                    if (!active.contains(b)) b,
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (active.isNotEmpty) ...[
                      const SectionTitle('Aktif'),
                      for (final b in active) VehicleBookingTile(booking: b),
                    ],
                    if (history.isNotEmpty) ...[
                      const SectionTitle('Riwayat'),
                      for (final b in history) VehicleBookingTile(booking: b),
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

/// Form: trip details and window first, then pick one of the cars free in that window.
class VehicleBookingFormPage extends ConsumerStatefulWidget {
  const VehicleBookingFormPage({super.key});

  @override
  ConsumerState<VehicleBookingFormPage> createState() => _VehicleBookingFormPageState();
}

class _VehicleBookingFormPageState extends ConsumerState<VehicleBookingFormPage> {
  final _form = GlobalKey<FormState>();
  final _purpose = TextEditingController();
  final _destination = TextEditingController();
  final _passengers = TextEditingController(text: '1');
  final _notes = TextEditingController();
  // Tomorrow: today 08:00 is usually already past the minimum lead time.
  late DateTime _startDay = todayInJakarta().add(const Duration(days: 1)), _endDay = _startDay;
  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0), _endTime = const TimeOfDay(hour: 17, minute: 0);
  List<Vehicle>? _cars;
  String? _vehicleId;
  bool _loading = false, _busy = false;

  DateTime get _startUtc => jakartaToUtc(_startDay, _startTime.hour, _startTime.minute);
  DateTime get _endUtc => jakartaToUtc(_endDay, _endTime.hour, _endTime.minute);
  int get _passengerCount => int.tryParse(_passengers.text) ?? 0;

  @override
  void dispose() {
    for (final c in [_purpose, _destination, _passengers, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Any change to the window invalidates the cars shown for the old one.
  void _changeWindow(VoidCallback change) => setState(() {
    change();
    if (_endDay.isBefore(_startDay)) _endDay = _startDay;
    _cars = null;
    _vehicleId = null;
  });

  Future<void> _findCars() async {
    if (!_endUtc.isAfter(_startUtc)) return showSnack(context, 'Waktu kembali harus setelah waktu berangkat.');
    setState(() => _loading = true);
    try {
      final cars = await ref.read(vehiclesRepositoryProvider).availability(_startUtc, _endUtc);
      if (mounted) setState(() => _cars = cars);
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_vehicleId == null) return showSnack(context, 'Pilih mobil terlebih dahulu.');
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(vehiclesRepositoryProvider)
          .create(
            vehicleId: _vehicleId!,
            purpose: _purpose.text,
            destination: _destination.text,
            startUtc: _startUtc,
            endUtc: _endUtc,
            passengers: _passengerCount,
            notes: _notes.text,
          );
      invalidateVehicleBookings(ref);
      if (mounted) context.pushReplacement('/mobil/$id');
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
      // A conflict means the list is stale: reload it.
      if (e.code == 'CONFLICT') await _findCars();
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
    if (picked != null) _changeWindow(() => start ? _startDay = picked : _endDay = picked);
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _startTime : _endTime);
    if (picked != null) _changeWindow(() => start ? _startTime = picked : _endTime = picked);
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

  Widget _car(Vehicle v) {
    final tooSmall = v.seatCapacity < _passengerCount;
    final free = v.availability == 'available' && !tooSmall;
    final selected = v.id == _vehicleId;
    final (label, color) = switch (v.availability) {
      _ when tooSmall => ('Kursi tidak cukup', PlnColors.neutral),
      'available' => ('Tersedia', PlnColors.success),
      'pending' => ('Menunggu persetujuan', PlnColors.warning),
      _ => ('Sudah dipesan', PlnColors.red),
    };
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? PlnColors.blue : PlnColors.border, width: selected ? 2 : 1),
      ),
      child: ListTile(
        enabled: free,
        selected: selected,
        onTap: () => setState(() => _vehicleId = v.id),
        leading: const Icon(Icons.directions_car_outlined),
        title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${v.plateNumber} · ${v.seatCapacity} kursi'),
            const SizedBox(height: 4),
            StatusBadge(label: label, color: color),
          ],
        ),
        trailing: selected ? const Icon(Icons.check_circle, color: PlnColors.blue) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pesan Mobil')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _purpose,
            decoration: const InputDecoration(labelText: 'Keperluan *', prefixIcon: Icon(Icons.work_outline)),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Keperluan wajib diisi.' : null,
          ),
          TextFormField(
            controller: _destination,
            decoration: const InputDecoration(labelText: 'Tujuan *', prefixIcon: Icon(Icons.place_outlined)),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().isEmpty ? 'Tujuan wajib diisi.' : null,
          ),
          TextFormField(
            controller: _passengers,
            decoration: const InputDecoration(labelText: 'Jumlah penumpang *', prefixIcon: Icon(Icons.groups_outlined)),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {
              if (_cars?.any((v) => v.id == _vehicleId && v.seatCapacity < _passengerCount) ?? false) {
                _vehicleId = null;
              }
            }),
            validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Masukkan jumlah penumpang (minimal 1).' : null,
          ),
          const SizedBox(height: 8),
          _when('Berangkat', true),
          _when('Kembali', false),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : _findCars,
            icon: const Icon(Icons.search),
            label: Text(_cars == null ? 'Cek mobil tersedia' : 'Muat ulang ketersediaan'),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_cars != null) ...[
            const SectionTitle('Pilih mobil'),
            if (_cars!.isEmpty)
              const MessageView(icon: Icons.directions_car_outlined, text: 'Belum ada mobil yang terdaftar.')
            else
              for (final v in _cars!) _car(v),
          ],
          const SizedBox(height: 8),
          TextFormField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Catatan (opsional)', alignLabelWithHint: true),
            maxLines: 3,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy || _vehicleId == null ? null : _submit,
            icon: const Icon(Icons.send),
            label: const Text('Kirim pengajuan'),
          ),
        ],
      ),
    ),
  );
}

class VehicleBookingDetailPage extends ConsumerStatefulWidget {
  const VehicleBookingDetailPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<VehicleBookingDetailPage> createState() => _VehicleBookingDetailPageState();
}

class _VehicleBookingDetailPageState extends ConsumerState<VehicleBookingDetailPage> {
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
        invalidateVehicleBookings(ref, widget.id);
      }
    }
  }

  Widget _row(IconData icon, String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: PlnColors.blue),
    title: Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
    subtitle: Text(value, style: const TextStyle(fontSize: 15, color: PlnColors.ink)),
  );

  Widget _body(VehicleBooking b) {
    final repo = ref.read(vehiclesRepositoryProvider);
    final roles = ref.watch(currentProfileProvider).value?.roles ?? const <String>{};
    final isOwner = b.organizerId == ref.read(authRepositoryProvider).userId;
    final isAdmin = roles.contains('super_admin') || roles.contains('transport_admin');
    final canDecide =
        b.status == BookingStatus.pendingApproval && (roles.contains('approver') || roles.contains('super_admin'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                b.code,
                style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.muted),
              ),
            ),
            StatusBadge(label: b.status.label, color: b.status.color, icon: b.status.icon),
          ],
        ),
        const SizedBox(height: 8),
        _row(Icons.place_outlined, 'Tujuan', b.destination),
        _row(Icons.work_outline, 'Keperluan', b.purpose),
        _row(Icons.schedule, 'Waktu', fmtTrip(b.startAt, b.endAt)),
        _row(Icons.directions_car_outlined, 'Mobil', '${b.vehicleName} · ${b.plateNumber}'),
        _row(Icons.groups_outlined, 'Penumpang', '${b.passengerCount} orang'),
        if (b.organizerName != null) _row(Icons.person_outline, 'Pemesan', b.organizerName!),
        if (b.notes != null) _row(Icons.notes, 'Catatan', b.notes!),
        if (b.rejectionReason != null) _row(Icons.cancel_outlined, 'Alasan penolakan', b.rejectionReason!),
        if (b.cancellationReason != null) _row(Icons.block, 'Alasan pembatalan', b.cancellationReason!),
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
                          if (reason != null) await _run(() => repo.reject(b.id, reason), 'Pengajuan ditolak.');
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
                    final reason = await askReason(
                      context,
                      title: 'Batalkan pemesanan mobil',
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail Pemesanan Mobil')),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(vehicleBookingProvider(widget.id).future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AsyncSection(
            value: ref.watch(vehicleBookingProvider(widget.id)),
            onRetry: () => ref.invalidate(vehicleBookingProvider(widget.id)),
            builder: _body,
          ),
        ],
      ),
    ),
  );
}

/// Super admin: the fleet. Cars are deactivated rather than deleted so booking history stays intact.
class VehicleAdminPage extends ConsumerWidget {
  const VehicleAdminPage({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Vehicle? v]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _VehicleDialog(vehicle: v),
    );
    if (saved == true) {
      ref.invalidate(allVehiclesProvider);
      if (context.mounted) showSnack(context, 'Data mobil disimpan.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Kelola Mobil')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(context, ref),
      icon: const Icon(Icons.add),
      label: const Text('Tambah mobil'),
    ),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(allVehiclesProvider.future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          AsyncSection(
            value: ref.watch(allVehiclesProvider),
            onRetry: () => ref.invalidate(allVehiclesProvider),
            builder: (cars) => cars.isEmpty
                ? const MessageView(icon: Icons.directions_car_outlined, text: 'Belum ada mobil.')
                : Column(
                    children: [
                      for (final v in cars)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.directions_car_outlined),
                            title: Text(v.name),
                            subtitle: Text('${v.plateNumber} · ${v.seatCapacity} kursi'),
                            trailing: v.isActive
                                ? const Icon(Icons.edit_outlined)
                                : const StatusBadge(label: 'Nonaktif', color: PlnColors.neutral, icon: Icons.block),
                            onTap: () => _edit(context, ref, v),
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

class _VehicleDialog extends ConsumerStatefulWidget {
  const _VehicleDialog({this.vehicle});

  final Vehicle? vehicle;

  @override
  ConsumerState<_VehicleDialog> createState() => _VehicleDialogState();
}

class _VehicleDialogState extends ConsumerState<_VehicleDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.vehicle?.name);
  late final _plate = TextEditingController(text: widget.vehicle?.plateNumber);
  late final _seats = TextEditingController(text: widget.vehicle?.seatCapacity.toString());
  late bool _active = widget.vehicle?.isActive ?? true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _plate, _seats]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(vehiclesRepositoryProvider)
          .save(
            id: widget.vehicle?.id,
            name: _name.text,
            plateNumber: _plate.text,
            seatCapacity: int.parse(_seats.text),
            isActive: _active,
          );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v ?? '').trim().isEmpty ? 'Wajib diisi.' : null;
    return AlertDialog(
      title: Text(widget.vehicle == null ? 'Tambah mobil' : 'Ubah mobil'),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              const SizedBox(),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama mobil *', hintText: 'mis. Toyota Innova'),
                validator: required,
              ),
              TextFormField(
                controller: _plate,
                decoration: const InputDecoration(labelText: 'Nomor polisi *', hintText: 'mis. B 1234 ABC'),
                textCapitalization: TextCapitalization.characters,
                validator: required,
              ),
              TextFormField(
                controller: _seats,
                decoration: const InputDecoration(labelText: 'Jumlah kursi *'),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Minimal 1.' : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif (dapat dipesan)'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
      ],
    );
  }
}

final carAvailabilityProvider = FutureProvider.autoDispose.family<List<Vehicle>, (DateTime, DateTime)>(
  (ref, w) => ref.watch(vehiclesRepositoryProvider).availability(w.$1, w.$2),
);

/// Beranda: which cars are free on a day between two times (Asia/Jakarta wall-clock).
class CarAvailabilityPanel extends ConsumerStatefulWidget {
  const CarAvailabilityPanel({super.key});

  @override
  ConsumerState<CarAvailabilityPanel> createState() => _CarAvailabilityPanelState();
}

class _CarAvailabilityPanelState extends ConsumerState<CarAvailabilityPanel> {
  DateTime _day = todayInJakarta();
  TimeOfDay _start = const TimeOfDay(hour: 8, minute: 0), _end = const TimeOfDay(hour: 17, minute: 0);

  (DateTime, DateTime) get _window =>
      (jakartaToUtc(_day, _start.hour, _start.minute), jakartaToUtc(_day, _end.hour, _end.minute));

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: todayInJakarta(),
      lastDate: todayInJakarta().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _day = picked);
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(context: context, initialTime: start ? _start : _end);
    if (picked == null) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  Widget _tile(IconData icon, String label, String value, VoidCallback onTap) => Expanded(
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(icon, color: PlnColors.blue),
      title: Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
      subtitle: Text(
        value,
        style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
      ),
      onTap: onTap,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final w = _window;
    final valid = w.$2.isAfter(w.$1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: PlnColors.border),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  _tile(
                    Icons.calendar_month_outlined,
                    'Tanggal',
                    DateFormat('EEE, d MMM y', 'id').format(_day),
                    _pickDay,
                  ),
                ],
              ),
              Row(
                children: [
                  _tile(Icons.schedule, 'Berangkat', '${hhmm(_start)} WIB', () => _pickTime(true)),
                  _tile(Icons.schedule, 'Kembali', '${hhmm(_end)} WIB', () => _pickTime(false)),
                ],
              ),
            ],
          ),
        ),
        if (!valid)
          const MessageView(icon: Icons.info_outline, text: 'Jam kembali harus setelah jam berangkat.')
        else
          AsyncSection(
            value: ref.watch(carAvailabilityProvider(w)),
            onRetry: () => ref.invalidate(carAvailabilityProvider(w)),
            builder: (cars) {
              if (cars.isEmpty) {
                return const MessageView(icon: Icons.directions_car_outlined, text: 'Belum ada mobil yang terdaftar.');
              }
              final free = cars.where((v) => v.availability == 'available').length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                    child: Text(
                      '$free dari ${cars.length} mobil tersedia',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
                    ),
                  ),
                  for (final v in cars)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.directions_car_outlined),
                        title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${v.plateNumber} · ${v.seatCapacity} kursi'),
                        trailing: switch (v.availability) {
                          'available' => const StatusBadge(label: 'Tersedia', color: PlnColors.success),
                          'pending' => const StatusBadge(label: 'Menunggu', color: PlnColors.warning),
                          _ => const StatusBadge(label: 'Dipakai', color: PlnColors.red),
                        },
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}
