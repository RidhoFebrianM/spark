import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/app_failure.dart';
import '../../../core/jakarta_time.dart';
import '../../../core/widgets.dart';
import '../../rooms/data/rooms_repository.dart';
import '../../rooms/domain/room.dart';
import '../../rooms/domain/room_availability.dart';
import '../../rooms/presentation/availability_page.dart';
import '../data/bookings_repository.dart';
import '../domain/booking.dart';
import '../domain/booking_draft.dart';

/// Eight-step booking form (PRD 4.4). The draft lives in this state, so going back never loses data.
class BookingWizardPage extends ConsumerStatefulWidget {
  const BookingWizardPage({super.key});

  @override
  ConsumerState<BookingWizardPage> createState() => _BookingWizardPageState();
}

class _BookingWizardPageState extends ConsumerState<BookingWizardPage> {
  static const _titles = [
    'Informasi rapat',
    'Peserta & metode',
    'Pilih ruangan',
    'Pengaturan tempat',
    'Multimedia',
    'Konsumsi',
    'Penjemputan tamu',
    'Review & kirim',
  ];
  static const _icons = [
    Icons.edit_note,
    Icons.groups_outlined,
    Icons.meeting_room_outlined,
    Icons.chair_outlined,
    Icons.tv_outlined,
    Icons.restaurant_outlined,
    Icons.directions_car_outlined,
    Icons.fact_check_outlined,
  ];
  static const _roomStep = 2;

  final draft = BookingDraft();
  final _forms = List.generate(_titles.length, (_) => GlobalKey<FormState>());
  final _requiredFacilities = <String>{};
  int _step = 0;
  bool _submitting = false;

  AvailabilityQuery get _query =>
      (startUtc: draft.startUtc, endUtc: draft.endUtc, participants: draft.participantCount);

  Room? get _room {
    final rooms = ref.read(roomsProvider).value ?? const <Room>[];
    for (final r in rooms) {
      if (r.id == draft.roomId) return r;
    }
    return null;
  }

  bool _validate(int step) {
    if (!(_forms[step].currentState?.validate() ?? true)) return false;
    String? problem;
    if (step == 0 && draft.endUtc.isBefore(draft.startUtc.add(const Duration(minutes: 1)))) {
      problem = 'Jam selesai harus setelah jam mulai.';
    } else if (step == _roomStep && draft.roomId == null) {
      problem = 'Pilih ruangan yang tersedia terlebih dahulu.';
    }
    if (problem != null) showSnack(context, problem);
    return problem == null;
  }

  void _next() {
    if (_validate(_step)) setState(() => _step++);
  }

  Future<void> _submit() async {
    if (_submitting) return; // no double submission
    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await ref.read(bookingsRepositoryProvider).create(draft);
      if (!mounted) return;
      invalidateBookings(ref);
      context.pushReplacement('/booking/$id');
      messenger.showSnackBar(const SnackBar(content: Text('Pemesanan berhasil dikirim.')));
    } on AppFailure catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      const roomCodes = {'CONFLICT', 'CAPACITY', 'FACILITY_UNAVAILABLE', 'LAYOUT_NOT_ALLOWED', 'ROOM_INACTIVE'};
      const timeCodes = {'INVALID_TIME', 'INVALID_DURATION', 'OUTSIDE_HOURS', 'TOO_SOON', 'TOO_FAR'};
      ref.invalidate(availabilityProvider(_query));
      setState(() {
        if (roomCodes.contains(e.code)) _step = _roomStep;
        if (timeCodes.contains(e.code)) _step = 0;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(roomsProvider); // keep room details loaded for steps 3–5
    final last = _step == _titles.length - 1;
    return Scaffold(
      appBar: AppBar(title: const Text('Pesan Ruang')),
      // Buttons live in the body (not bottomNavigationBar) so they ride above the keyboard.
      body: Column(
        children: [
          _Progress(
            step: _step,
            title: _titles[_step],
            icon: _icons[_step],
            total: _titles.length,
            onBack: _submitting ? null : (i) => setState(() => _step = i),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              // Entrance-only animation: unlike AnimatedSwitcher it never keeps the outgoing step mounted,
              // so fast back/next taps can't put the same Form GlobalKey in the tree twice.
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_step),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                builder: (_, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(16 * (1 - t), 0), child: child),
                ),
                child: Form(key: _forms[_step], child: _content(_step)),
              ),
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: PlnColors.border)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  if (_step > 0) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _submitting ? null : () => setState(() => _step--),
                      child: const Text('Kembali'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        backgroundColor: last ? PlnColors.success : PlnColors.blue,
                      ),
                      onPressed: _submitting ? null : (last ? _submit : _next),
                      child: _submitting
                          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  last ? 'Kirim pengajuan' : 'Lanjut',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                ),
                                const SizedBox(width: 6),
                                Icon(last ? Icons.send_rounded : Icons.arrow_forward_rounded, size: 18),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(int i) => switch (i) {
    0 => _info(),
    1 => _participants(),
    2 => _roomPicker(),
    3 => _layout(),
    4 => _multimedia(),
    5 => _catering(),
    6 => _transport(),
    _ => _review(),
  };

  // ---------------------------------------------------------------- steps

  Widget _info() => _Fields([
    TextFormField(
      initialValue: draft.title,
      decoration: const InputDecoration(labelText: 'Judul rapat *', prefixIcon: Icon(Icons.title)),
      maxLength: 200,
      onChanged: (v) => draft.title = v,
      validator: (v) => (v ?? '').trim().isEmpty ? 'Judul rapat wajib diisi.' : null,
    ),
    TextFormField(
      initialValue: draft.agenda,
      decoration: const InputDecoration(labelText: 'Agenda / tujuan rapat', alignLabelWithHint: true),
      maxLines: 3,
      onChanged: (v) => draft.agenda = v,
    ),
    _PickerTile(
      icon: Icons.calendar_month_outlined,
      label: 'Tanggal',
      value: DateFormat('EEEE, d MMMM y', 'id').format(draft.day),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: draft.day,
          firstDate: todayInJakarta(),
          lastDate: todayInJakarta().add(const Duration(days: 365)),
        );
        if (picked != null) setState(() => draft.day = picked);
      },
    ),
    Row(
      children: [
        Expanded(child: _timeTile('Mulai', draft.start, (t) => draft.start = t)),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.arrow_forward_rounded, size: 18, color: PlnColors.muted),
        ),
        Expanded(child: _timeTile('Selesai', draft.end, (t) => draft.end = t)),
      ],
    ),
    TextFormField(
      initialValue: draft.responsiblePerson,
      decoration: const InputDecoration(labelText: 'Penanggung jawab rapat', prefixIcon: Icon(Icons.person_outline)),
      onChanged: (v) => draft.responsiblePerson = v,
    ),
  ]);

  Widget _participants() => _Fields([
    TextFormField(
      initialValue: draft.participantCount?.toString(),
      decoration: const InputDecoration(labelText: 'Jumlah peserta *', prefixIcon: Icon(Icons.groups_outlined)),
      keyboardType: TextInputType.number,
      onChanged: (v) => draft.participantCount = int.tryParse(v),
      validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Masukkan jumlah peserta (minimal 1).' : null,
    ),
    const _FieldLabel('Jenis peserta'),
    _Pills(
      options: participantTypeLabels,
      selected: {draft.participantType},
      onTap: (v) => setState(() => draft.participantType = v!),
    ),
    const _FieldLabel('Mode rapat'),
    _Pills(
      options: meetingModeLabels,
      selected: {draft.meetingMode},
      onTap: (v) => setState(() => draft.meetingMode = v!),
    ),
    if (draft.meetingMode == 'hybrid')
      const _Hint(
        icon: Icons.videocam_outlined,
        text: 'Rapat hybrid: pilih ruangan dengan kamera konferensi dan centang di tahap Multimedia.',
      ),
    TextFormField(
      initialValue: draft.reference,
      decoration: const InputDecoration(labelText: 'Nama kegiatan / referensi (opsional)'),
      onChanged: (v) => draft.reference = v,
    ),
    TextFormField(
      initialValue: draft.notes,
      decoration: const InputDecoration(labelText: 'Catatan tambahan', alignLabelWithHint: true),
      maxLines: 2,
      onChanged: (v) => draft.notes = v,
    ),
  ]);

  Widget _roomPicker() {
    final availability = ref.watch(availabilityProvider(_query));
    final rooms = {for (final r in ref.watch(roomsProvider).value ?? const <Room>[]) r.id: r};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _Meta(Icons.event_outlined, DateFormat('EEE, d MMM y', 'id').format(draft.day)),
                  _Meta(Icons.schedule, '${hhmm(draft.start)}–${hhmm(draft.end)} WIB'),
                  _Meta(Icons.groups_outlined, '${draft.participantCount ?? '-'} peserta'),
                ],
              ),
              const SizedBox(height: 14),
              const _FieldLabel('Fasilitas wajib (opsional)'),
              const SizedBox(height: 8),
              _Pills(
                options: facilityLabels,
                selected: _requiredFacilities,
                onTap: (f) => setState(
                  () => _requiredFacilities.contains(f) ? _requiredFacilities.remove(f) : _requiredFacilities.add(f!),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        AsyncSection(
          value: availability,
          onRetry: () => ref.invalidate(availabilityProvider(_query)),
          builder: (list) => Column(children: [for (final a in list) _roomOption(a, rooms[a.roomId])]),
        ),
      ],
    );
  }

  Widget _roomOption(RoomAvailability a, Room? room) {
    final missing = [
      for (final f in _requiredFacilities)
        if (!(room?.features.containsKey(f) ?? false)) facilityLabels[f]!,
    ];
    final selectable = a.status == AvailabilityStatus.available && missing.isEmpty;
    final facilities = room == null || room.features.isEmpty
        ? null
        : 'Fasilitas: ${room.features.keys.map((f) => facilityLabels[f] ?? f).join(', ')}';
    return Opacity(
      opacity: selectable || draft.roomId == a.roomId ? 1 : 0.6,
      child: RoomAvailabilityTile(
        room: a,
        selected: draft.roomId == a.roomId,
        extra: missing.isEmpty ? facilities : 'Fasilitas tidak tersedia: ${missing.join(', ')}',
        onTap: selectable
            ? () => setState(() {
                draft.selectRoom(a.roomId, a.name);
                for (final f in _requiredFacilities) {
                  draft.facilities[f] = 1;
                }
              })
            : null,
      ),
    );
  }

  Widget _layout() {
    final room = _room;
    final layouts = room?.allowedLayouts ?? const <String>[];
    return _Fields([
      if (layouts.isEmpty)
        const _Hint(icon: Icons.info_outline, text: 'Ruangan ini tidak memiliki pilihan pengaturan tempat.')
      else ...[
        const _FieldLabel('Pengaturan tempat'),
        _Pills(
          options: {'': 'Tidak perlu', for (final l in layouts) l: layoutLabels[l] ?? l},
          selected: {draft.layoutType ?? ''},
          onTap: (v) => setState(() => draft.layoutType = v == '' ? null : v),
        ),
      ],
      TextFormField(
        initialValue: draft.layoutNotes,
        decoration: const InputDecoration(
          labelText: 'Kebutuhan khusus / catatan untuk petugas fasilitas',
          alignLabelWithHint: true,
        ),
        maxLines: 2,
        onChanged: (v) => draft.layoutNotes = v,
      ),
    ]);
  }

  Widget _multimedia() {
    final features = _room?.features ?? const <String, int>{};
    return _Fields([
      if (features.isEmpty)
        const _Hint(icon: Icons.info_outline, text: 'Ruangan ini belum memiliki data fasilitas multimedia.'),
      if (draft.meetingMode == 'hybrid' && !features.containsKey('conference_camera'))
        const _Hint(
          icon: Icons.warning_amber,
          text: 'Rapat hybrid, tetapi ruangan ini tidak memiliki kamera konferensi.',
          color: PlnColors.warning,
        ),
      for (final f in features.entries) _facilityRow(f.key, f.value),
    ]);
  }

  Widget _facilityRow(String type, int available) {
    final qty = draft.facilities[type];
    final on = qty != null;
    return Container(
      decoration: BoxDecoration(
        color: on ? PlnColors.blue.withValues(alpha: 0.05) : PlnColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? PlnColors.blue : PlnColors.border, width: on ? 1.5 : 1),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              Checkbox(
                value: on,
                onChanged: (v) => setState(() => v! ? draft.facilities[type] = 1 : draft.facilities.remove(type)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      facilityLabels[type] ?? type,
                      style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
                    ),
                    Text('Tersedia: $available', style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
                  ],
                ),
              ),
              if (on)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: PlnColors.border),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Kurangi',
                        onPressed: qty > 1 ? () => setState(() => draft.facilities[type] = qty - 1) : null,
                        icon: const Icon(Icons.remove, size: 18),
                      ),
                      Text('$qty', style: const TextStyle(fontWeight: FontWeight.w800)),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Tambah',
                        onPressed: qty < available ? () => setState(() => draft.facilities[type] = qty + 1) : null,
                        icon: const Icon(Icons.add, size: 18),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (on)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 0, 8),
              child: TextFormField(
                initialValue: draft.facilityNotes[type],
                decoration: const InputDecoration(labelText: 'Catatan khusus', isDense: true),
                onChanged: (v) => draft.facilityNotes[type] = v,
              ),
            ),
        ],
      ),
    );
  }

  Widget _catering() => _Fields([
    const _FieldLabel('Jenis konsumsi'),
    _Pills(
      options: {'': 'Tanpa konsumsi', ...cateringLabels},
      selected: {draft.cateringType ?? ''},
      onTap: (v) => setState(() => draft.cateringType = v == '' ? null : v),
    ),
    if (draft.cateringType != null) ...[
      if (draft.hasSnack2) _FieldLabel(draft.cateringType == 'snack' ? 'Snack 1' : 'Penyajian 1'),
      TextFormField(
        initialValue: (draft.cateringQuantity ?? draft.participantCount)?.toString(),
        decoration: const InputDecoration(
          labelText: 'Jumlah paket',
          helperText: 'Default mengikuti jumlah peserta',
          prefixIcon: Icon(Icons.lunch_dining_outlined),
        ),
        keyboardType: TextInputType.number,
        onChanged: (v) => draft.cateringQuantity = int.tryParse(v),
        validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Jumlah paket minimal 1.' : null,
      ),
      _timeTile('Waktu penyajian', draft.cateringTime ?? draft.start, (t) => draft.cateringTime = t),
      TextFormField(
        initialValue: draft.cateringNotes,
        decoration: const InputDecoration(
          labelText: 'Catatan konsumsi (opsional, mis. alergi)',
          alignLabelWithHint: true,
        ),
        maxLines: 2,
        onChanged: (v) => draft.cateringNotes = v,
      ),
      if (draft.offersSnack2) ...[
        Material(
          color: PlnColors.background,
          borderRadius: BorderRadius.circular(16),
          child: SwitchListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            secondary: const Icon(Icons.cookie_outlined, color: PlnColors.blue),
            title: const Text('Tambah Snack 2'),
            subtitle: const Text('Snack kedua dengan jam saji sendiri'),
            value: draft.snack2,
            onChanged: (v) => setState(() => draft.snack2 = v),
          ),
        ),
        if (draft.snack2) ...[
          const _FieldLabel('Snack 2'),
          TextFormField(
            initialValue: (draft.snack2Quantity ?? draft.participantCount)?.toString(),
            decoration: const InputDecoration(
              labelText: 'Jumlah paket Snack 2',
              prefixIcon: Icon(Icons.cookie_outlined),
            ),
            keyboardType: TextInputType.number,
            onChanged: (v) => draft.snack2Quantity = int.tryParse(v),
            validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Jumlah paket minimal 1.' : null,
          ),
          _timeTile('Waktu penyajian Snack 2', draft.snack2Time ?? draft.snack2Default, (t) => draft.snack2Time = t),
          TextFormField(
            initialValue: draft.snack2Notes,
            decoration: const InputDecoration(labelText: 'Catatan Snack 2 (opsional)'),
            onChanged: (v) => draft.snack2Notes = v,
          ),
        ],
      ],
    ],
  ]);

  Widget _transport() => _Fields([
    Material(
      color: PlnColors.background,
      borderRadius: BorderRadius.circular(16),
      child: SwitchListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        secondary: const Icon(Icons.directions_car_outlined, color: PlnColors.blue),
        title: const Text('Butuh penjemputan tamu / narasumber'),
        value: draft.needsPickup,
        onChanged: (v) => setState(() => draft.needsPickup = v),
      ),
    ),
    if (draft.needsPickup) ...[
      const _Hint(
        icon: Icons.lock_outline,
        text: 'Data tamu hanya dapat dilihat oleh Anda, admin transportasi, dan admin fasilitas.',
      ),
      TextFormField(
        initialValue: draft.guestName,
        decoration: const InputDecoration(
          labelText: 'Nama tamu / narasumber *',
          prefixIcon: Icon(Icons.person_outline),
        ),
        onChanged: (v) => draft.guestName = v,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Nama tamu wajib diisi.' : null,
      ),
      TextFormField(
        initialValue: draft.guestCount.toString(),
        decoration: const InputDecoration(labelText: 'Jumlah tamu', prefixIcon: Icon(Icons.groups_outlined)),
        keyboardType: TextInputType.number,
        onChanged: (v) => draft.guestCount = int.tryParse(v) ?? 0,
        validator: (v) => (int.tryParse(v ?? '') ?? 0) < 1 ? 'Minimal 1 tamu.' : null,
      ),
      _timeTile('Waktu jemput (hari rapat)', draft.pickupTime, (t) => draft.pickupTime = t),
      TextFormField(
        initialValue: draft.pickupLocation,
        decoration: const InputDecoration(labelText: 'Titik penjemputan *', prefixIcon: Icon(Icons.place_outlined)),
        onChanged: (v) => draft.pickupLocation = v,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Titik penjemputan wajib diisi.' : null,
      ),
      TextFormField(
        initialValue: draft.destination,
        decoration: InputDecoration(
          labelText: 'Tujuan antar',
          hintText: _room?.location ?? 'Lokasi ruangan',
          prefixIcon: const Icon(Icons.flag_outlined),
        ),
        onChanged: (v) => draft.destination = v,
      ),
      TextFormField(
        initialValue: draft.contact,
        decoration: const InputDecoration(
          labelText: 'Nomor kontak operasional (opsional)',
          prefixIcon: Icon(Icons.phone_outlined),
        ),
        keyboardType: TextInputType.phone,
        onChanged: (v) => draft.contact = v,
      ),
      TextFormField(
        initialValue: draft.transportNotes,
        decoration: const InputDecoration(labelText: 'Catatan untuk petugas transportasi'),
        onChanged: (v) => draft.transportNotes = v,
      ),
    ],
  ]);

  Widget _review() {
    final approval = ref.watch(approvalRequiredProvider).value;
    final facilities = draft.facilities.entries.map((e) => '${facilityLabels[e.key] ?? e.key} ×${e.value}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Headline: what, when, where.
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [PlnColors.navy, PlnColors.blue],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                draft.title,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              _ReviewChip(Icons.event_outlined, fmtRange(draft.startUtc, draft.endUtc)),
              const SizedBox(height: 6),
              _ReviewChip(Icons.meeting_room_outlined, draft.roomName ?? '-'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Section(
          child: Column(
            children: [
              if (draft.agenda.trim().isNotEmpty) _ReviewRow(Icons.notes, 'Agenda', draft.agenda),
              _ReviewRow(
                Icons.groups_outlined,
                'Peserta',
                '${draft.participantCount} · ${participantTypeLabels[draft.participantType]} · '
                    '${meetingModeLabels[draft.meetingMode]}',
              ),
              _ReviewRow(
                Icons.chair_outlined,
                'Layout',
                draft.layoutType == null ? '-' : layoutLabels[draft.layoutType]!,
              ),
              _ReviewRow(Icons.tv_outlined, 'Multimedia', facilities.isEmpty ? '-' : facilities.join(', ')),
              _ReviewRow(
                Icons.restaurant_outlined,
                'Konsumsi',
                draft.cateringType == null
                    ? 'Tanpa konsumsi'
                    : [
                        '${draft.hasSnack2 && draft.cateringType == 'snack' ? 'Snack 1' : cateringLabels[draft.cateringType]}'
                            ' ×${draft.cateringQuantity ?? draft.participantCount}'
                            ' · ${hhmm(draft.cateringTime ?? draft.start)}',
                        if (draft.hasSnack2)
                          'Snack 2 ×${draft.snack2Quantity ?? draft.participantCount}'
                              ' · ${hhmm(draft.snack2Time ?? draft.snack2Default)}',
                      ].join('\n'),
              ),
              _ReviewRow(
                Icons.directions_car_outlined,
                'Penjemputan',
                draft.needsPickup ? '${draft.guestName} (${draft.guestCount}) · ${hhmm(draft.pickupTime)}' : 'Tidak',
              ),
              if (draft.notes.trim().isNotEmpty) _ReviewRow(Icons.sticky_note_2_outlined, 'Catatan', draft.notes),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Hint(
          icon: Icons.verified_outlined,
          text: switch (approval) {
            true => 'Pengajuan akan berstatus "Menunggu persetujuan" dan slot ditahan sampai diputuskan approver.',
            false => 'Pemesanan langsung terkonfirmasi jika ruangan masih tersedia.',
            null => 'Memuat kebijakan persetujuan…',
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- helpers

  Widget _timeTile(String label, TimeOfDay value, void Function(TimeOfDay) set) => _PickerTile(
    icon: Icons.schedule,
    label: label,
    value: '${hhmm(value)} WIB',
    onTap: () async {
      final picked = await showTimePicker(context: context, initialTime: value);
      if (picked != null) setState(() => set(picked));
    },
  );
}

/// "Langkah 3 dari 8", the step title, and a segmented bar; finished segments are tappable to go back.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.step,
    required this.title,
    required this.icon,
    required this.total,
    required this.onBack,
  });

  final int step;
  final String title;
  final IconData icon;
  final int total;
  final ValueChanged<int>? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: PlnColors.blue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: PlnColors.blue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Langkah ${step + 1} dari $total',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: PlnColors.muted),
                  ),
                  Text(
                    title,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: PlnColors.ink),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < total; i++)
              Expanded(
                child: Semantics(
                  button: i < step,
                  label: 'Langkah ${i + 1}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: i < step && onBack != null ? () => onBack!(i) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        height: 6,
                        decoration: BoxDecoration(
                          color: i < step
                              ? PlnColors.blue
                              : i == step
                              ? PlnColors.cyan
                              : PlnColors.border,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// White card holding a step's fields.
class _Section extends StatelessWidget {
  const _Section({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PlnColors.border),
    ),
    child: child,
  );
}

class _Fields extends StatelessWidget {
  const _Fields(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _Section(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: i == children.length - 1 ? 0 : 14),
            child: c,
          ),
      ],
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PlnColors.ink),
  );
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({required this.icon, required this.label, required this.value, required this.onTap});

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label $value',
    excludeSemantics: true,
    child: Material(
      color: PlnColors.background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: PlnColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
                    Text(
                      value,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: PlnColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Pill choices: single-select when [selected] holds one value, multi-select for facility filters.
class _Pills extends StatelessWidget {
  const _Pills({required this.options, required this.selected, required this.onTap});

  final Map<String, String> options;
  final Set<String> selected;
  final ValueChanged<String?> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options.entries)
        Semantics(
          button: true,
          selected: selected.contains(o.key),
          child: Material(
            color: selected.contains(o.key) ? PlnColors.blue : PlnColors.background,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onTap(o.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected.contains(o.key)) ...[
                      const Icon(Icons.check, size: 16, color: Colors.white),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      o.value,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selected.contains(o.key) ? Colors.white : PlnColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: PlnColors.blue),
      const SizedBox(width: 5),
      Text(
        text,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: PlnColors.ink),
      ),
    ],
  );
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text, this.color = PlnColors.blue});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

class _ReviewChip extends StatelessWidget {
  const _ReviewChip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16, color: PlnColors.yellow),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
    ],
  );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: PlnColors.muted),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          child: Text(label, style: const TextStyle(color: PlnColors.muted)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, color: PlnColors.ink),
          ),
        ),
      ],
    ),
  );
}
