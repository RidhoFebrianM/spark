import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/download/download.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../bookings/data/bookings_repository.dart';
import '../bookings/domain/booking.dart';
import '../trips/trip_pages.dart' show TripTile;
import '../trips/trips.dart';
import '../vehicles/vehicles.dart';
import 'report_export.dart';

/// One user's room usage in the report period.
class UserUsage {
  UserUsage(this.name, this.bookings);

  final String name;
  final List<Booking> bookings;

  Duration get total => bookings.fold(Duration.zero, (sum, b) => sum + b.endAt.difference(b.startAt));
  Set<String> get rooms => {for (final b in bookings) b.roomName};
}

/// Per organizer, most meetings first (then most hours, then name).
List<UserUsage> summarizeUsage(List<Booking> bookings) {
  final byUser = <String, List<Booking>>{};
  for (final b in bookings) {
    byUser.putIfAbsent(b.organizerId, () => []).add(b);
  }
  return [for (final list in byUser.values) UserUsage(list.first.organizerName ?? '-', list)]..sort(
    (a, b) => b.bookings.length != a.bookings.length
        ? b.bookings.length.compareTo(a.bookings.length)
        : b.total != a.total
        ? b.total.compareTo(a.total)
        : a.name.compareTo(b.name),
  );
}

/// "1 j 30 m".
String fmtDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  return [if (h > 0) '$h j', if (m > 0 || h == 0) '$m m'].join(' ');
}

String _csvCell(String raw) {
  // A leading = + - @ makes Excel run the cell as a formula (CSV injection); a leading quote keeps it plain text.
  final v = RegExp(r'^[=+\-@\t\r]').hasMatch(raw) ? "'$raw" : raw;
  return RegExp(r'[",;\n\r]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
}

/// Saves [report] as PDF / Excel / CSV under `fileBase.<ext>`; only the web build can download.
Future<void> exportReport(BuildContext context, String format, String fileBase, Report report, String csv) async {
  final ok = switch (format) {
    'pdf' => downloadBytes(
      '$fileBase.pdf',
      await buildReportPdf(report, logo: (await rootBundle.load('assets/images/logo_pln_ip.png')).buffer.asUint8List()),
      'application/pdf',
    ),
    'xlsx' => downloadBytes('$fileBase.xlsx', buildReportXlsx(report), xlsxMime),
    _ => downloadText('$fileBase.csv', csv),
  };
  if (!ok && context.mounted) showSnack(context, 'Unduh laporan hanya tersedia di versi web.');
}

/// App bar download button: PDF, Excel or CSV. Disabled when [onSelected] is null.
class DownloadMenu extends StatelessWidget {
  const DownloadMenu({super.key, required this.onSelected});

  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Unduh laporan',
    enabled: onSelected != null,
    onSelected: onSelected,
    icon: const Icon(Icons.download_outlined),
    itemBuilder: (_) => const [
      PopupMenuItem(
        value: 'pdf',
        child: ListTile(leading: Icon(Icons.picture_as_pdf_outlined), title: Text('PDF')),
      ),
      PopupMenuItem(
        value: 'xlsx',
        child: ListTile(leading: Icon(Icons.table_chart_outlined), title: Text('Excel (.xlsx)')),
      ),
      PopupMenuItem(
        value: 'csv',
        child: ListTile(leading: Icon(Icons.description_outlined), title: Text('CSV')),
      ),
    ],
  );
}

/// "Snack 1 ×20 (09:30)"; cancelled servings are left out.
List<String> cateringSummary(Booking b) => [
  for (final c in b.catering)
    if (c.status != PrepStatus.cancelled) '${b.cateringTitle(c)} ×${c.quantity} (${fmtTime(c.servingAt)})',
];

/// Report columns Snack 1 / Snack 2 / Makan siang as "×20 (09:30)", '' when not ordered.
/// "Snack & makan siang" is one serving, so it fills both Snack 1 and Makan siang.
({String snack1, String snack2, String lunch}) cateringColumns(Booking b) {
  final snacks = <String>[];
  var lunch = '';
  for (final c in b.catering) {
    if (c.status == PrepStatus.cancelled) continue;
    final v = '×${c.quantity} (${fmtTime(c.servingAt)})';
    if (c.type != 'lunch') snacks.add(v);
    if (c.type != 'snack') lunch = v;
  }
  return (snack1: snacks.elementAtOrNull(0) ?? '', snack2: snacks.elementAtOrNull(1) ?? '', lunch: lunch);
}

/// Total snack and lunch packs ordered (cancelled servings left out).
({int snack, int lunch}) cateringTotals(List<Booking> bookings) {
  var snack = 0, lunch = 0;
  for (final b in bookings) {
    for (final c in b.catering) {
      if (c.status == PrepStatus.cancelled) continue;
      if (c.type != 'lunch') snack += c.quantity;
      if (c.type != 'snack') lunch += c.quantity;
    }
  }
  return (snack: snack, lunch: lunch);
}

/// One row per booking, WIB times; opens directly in Excel / Sheets.
String usageCsv(List<Booking> bookings) {
  final rows = [
    [
      'Pengguna',
      'Kode',
      'Tanggal',
      'Mulai',
      'Selesai',
      'Durasi (menit)',
      'Ruangan',
      'Judul',
      'Peserta',
      'Status',
      'Snack 1',
      'Snack 2',
      'Makan siang',
    ],
    for (final b in bookings)
      [
        b.organizerName ?? '-',
        b.code,
        DateFormat('yyyy-MM-dd').format(utcToJakarta(b.startAt)),
        fmtTime(b.startAt),
        fmtTime(b.endAt),
        '${b.endAt.difference(b.startAt).inMinutes}',
        b.roomName,
        b.title,
        '${b.participantCount}',
        b.status.label,
        cateringColumns(b).snack1,
        cateringColumns(b).snack2,
        cateringColumns(b).lunch,
      ],
  ];
  return rows.map((r) => r.map(_csvCell).join(',')).join('\r\n');
}

/// PDF / Excel content: summary, recap per user, one row per booking.
Report usageReport(List<Booking> bookings, String period) {
  final users = summarizeUsage(bookings);
  final konsumsi = [for (final b in bookings) cateringColumns(b)];
  final totals = cateringTotals(bookings);
  return Report(
    title: 'Laporan Pemakaian Ruang Rapat',
    period: period,
    summary: [
      ('Pengguna', '${users.length}'),
      ('Rapat', '${bookings.length}'),
      ('Total waktu', fmtDuration(users.fold(Duration.zero, (sum, u) => sum + u.total))),
      ('Rapat dengan konsumsi', '${bookings.where((b) => cateringSummary(b).isNotEmpty).length}'),
      ('Paket snack', '${totals.snack}'),
      ('Paket makan siang', '${totals.lunch}'),
    ],
    tables: [
      ReportTable(
        'Rekap per pengguna',
        ['No', 'Pengguna', 'Jumlah rapat', 'Total waktu', 'Ruangan'],
        [
          for (final (i, u) in users.indexed)
            ['${i + 1}', u.name, '${u.bookings.length}', fmtDuration(u.total), u.rooms.join(', ')],
        ],
        widths: [5, 30, 13, 14, 45],
        center: {0, 2, 3},
      ),
      ReportTable(
        'Rincian pemesanan',
        [
          'No',
          'Tanggal',
          'Waktu (WIB)',
          'Durasi',
          'Ruangan',
          'Judul rapat',
          'Pengguna',
          'Peserta',
          'Snack 1',
          'Snack 2',
          'Makan siang',
          'Kode',
          'Status',
        ],
        [
          for (final (i, b) in bookings.indexed)
            [
              '${i + 1}',
              fmtDate(b.startAt),
              '${fmtTime(b.startAt)} - ${fmtTime(b.endAt)}',
              fmtDuration(b.endAt.difference(b.startAt)),
              b.roomName,
              b.title,
              b.organizerName ?? '-',
              '${b.participantCount}',
              konsumsi[i].snack1.isEmpty ? '-' : konsumsi[i].snack1,
              konsumsi[i].snack2.isEmpty ? '-' : konsumsi[i].snack2,
              konsumsi[i].lunch.isEmpty ? '-' : konsumsi[i].lunch,
              b.code,
              b.status.label,
            ],
        ],
        widths: [5, 14, 12, 9, 13, 22, 16, 8, 13, 13, 13, 12, 14],
        center: {0, 2, 3, 7, 8, 9, 10, 11},
      ),
    ],
  );
}

/// Key: first and last day (inclusive) of the period, Jakarta calendar dates.
final usageReportProvider = FutureProvider.autoDispose.family<List<Booking>, (DateTime, DateTime)>(
  (ref, period) => ref
      .watch(bookingsRepositoryProvider)
      .usage(jakartaToUtc(period.$1, 0, 0), jakartaToUtc(period.$2.add(const Duration(days: 1)), 0, 0)),
);

/// Super admin: who used the meeting rooms, how often and how long, in a chosen period.
class UsageReportPage extends ConsumerStatefulWidget {
  const UsageReportPage({super.key});

  @override
  ConsumerState<UsageReportPage> createState() => _UsageReportPageState();
}

class _UsageReportPageState extends ConsumerState<UsageReportPage> {
  late (DateTime, DateTime) _period = () {
    final t = todayInJakarta();
    return (DateTime(t.year, t.month), DateTime(t.year, t.month + 1, 0)); // this month
  }();

  String get _periodLabel {
    final f = DateFormat('d MMM y', 'id');
    return '${f.format(_period.$1)} – ${f.format(_period.$2)}';
  }

  Future<void> _pickPeriod() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: DateTime(todayInJakarta().year + 1, 12, 31),
      initialDateRange: DateTimeRange(start: _period.$1, end: _period.$2),
      helpText: 'Pilih periode laporan',
    );
    if (picked != null) setState(() => _period = (picked.start, picked.end));
  }

  void _download(List<Booking> bookings, String format) {
    final d = DateFormat('yyyyMMdd');
    exportReport(
      context,
      format,
      'laporan-ruang-rapat_${d.format(_period.$1)}-${d.format(_period.$2)}',
      usageReport(bookings, _periodLabel),
      usageCsv(bookings),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(usageReportProvider(_period));
    final bookings = report.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Pemakaian Ruang'),
        actions: [
          DownloadMenu(onSelected: bookings == null || bookings.isEmpty ? null : (f) => _download(bookings, f)),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(usageReportProvider(_period).future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: Text(_periodLabel),
                subtitle: const Text('Pemesanan terkonfirmasi & selesai'),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickPeriod,
              ),
            ),
            AsyncSection(
              value: report,
              onRetry: () => ref.invalidate(usageReportProvider(_period)),
              builder: (list) => list.isEmpty
                  ? const MessageView(
                      icon: Icons.assessment_outlined,
                      text: 'Tidak ada pemakaian ruang pada periode ini.',
                    )
                  : _Report(bookings: list),
            ),
          ],
        ),
      ),
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.bookings});

  final List<Booking> bookings;

  @override
  Widget build(BuildContext context) {
    final users = summarizeUsage(bookings);
    final total = users.fold(Duration.zero, (sum, u) => sum + u.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            _Stat(label: 'Pengguna', value: '${users.length}'),
            _Stat(label: 'Rapat', value: '${bookings.length}'),
            _Stat(label: 'Total waktu', value: fmtDuration(total)),
          ],
        ),
        if (bookings.length >= BookingsRepository.usageLimit)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Data dibatasi ${BookingsRepository.usageLimit} pemesanan pertama; persempit periode untuk laporan lengkap.',
              style: TextStyle(color: PlnColors.warning),
            ),
          ),
        const SectionTitle('Rekap per pengguna'),
        for (final u in users)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: CircleAvatar(
                backgroundColor: PlnColors.border,
                foregroundColor: PlnColors.ink,
                child: Text(u.name.isEmpty ? '?' : u.name.characters.first.toUpperCase()),
              ),
              title: Text(u.name),
              subtitle: Text('${u.bookings.length} rapat · ${fmtDuration(u.total)} · ${u.rooms.join(', ')}'),
              children: [
                for (final b in u.bookings)
                  ListTile(
                    dense: true,
                    title: Text(b.title),
                    subtitle: Text(
                      ['${b.roomName} · ${fmtRange(b.startAt, b.endAt)}', ...cateringSummary(b)].join('\n'),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/booking/${b.id}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: PlnColors.navy),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- car usage

/// One car's approved trips in the report period.
class CarUsage {
  CarUsage(this.name, this.plateNumber, this.trips);

  final String name;
  final String plateNumber;
  final List<VehicleBooking> trips;

  Duration get total => trips.fold(Duration.zero, (sum, t) => sum + t.endAt.difference(t.startAt));
  Set<String> get users => {for (final t in trips) t.organizerName ?? '-'};
}

/// Per car (plate numbers are unique), most trips first (then longest use, then name).
List<CarUsage> summarizeCarUsage(List<VehicleBooking> trips) {
  final byCar = <String, List<VehicleBooking>>{};
  for (final t in trips) {
    byCar.putIfAbsent(t.plateNumber, () => []).add(t);
  }
  return [for (final list in byCar.values) CarUsage(list.first.vehicleName, list.first.plateNumber, list)]..sort(
    (a, b) => b.trips.length != a.trips.length
        ? b.trips.length.compareTo(a.trips.length)
        : b.total != a.total
        ? b.total.compareTo(a.total)
        : a.name.compareTo(b.name),
  );
}

/// One row per trip, WIB date + time on both ends (trips may span days).
String carUsageCsv(List<VehicleBooking> trips) {
  final f = DateFormat('yyyy-MM-dd HH:mm');
  final rows = [
    [
      'Mobil',
      'Nomor polisi',
      'Kode',
      'Berangkat',
      'Kembali',
      'Durasi (menit)',
      'Pengguna',
      'Tujuan',
      'Keperluan',
      'Penumpang',
    ],
    for (final t in trips)
      [
        t.vehicleName,
        t.plateNumber,
        t.code,
        f.format(utcToJakarta(t.startAt)),
        f.format(utcToJakarta(t.endAt)),
        '${t.endAt.difference(t.startAt).inMinutes}',
        t.organizerName ?? '-',
        t.destination,
        t.purpose,
        '${t.passengerCount}',
      ],
  ];
  return rows.map((r) => r.map(_csvCell).join(',')).join('\r\n');
}

/// PDF / Excel content: summary, recap per car, one row per trip.
Report carUsageReport(List<VehicleBooking> trips, String period) {
  final cars = summarizeCarUsage(trips);
  final f = DateFormat('d MMM y HH:mm', 'id');
  return Report(
    title: 'Laporan Pemakaian Mobil',
    period: period,
    summary: [
      ('Mobil', '${cars.length}'),
      ('Perjalanan', '${trips.length}'),
      ('Total waktu', fmtDuration(cars.fold(Duration.zero, (sum, c) => sum + c.total))),
    ],
    tables: [
      ReportTable(
        'Rekap per mobil',
        ['No', 'Mobil', 'Nomor polisi', 'Jumlah perjalanan', 'Total waktu', 'Pengguna'],
        [
          for (final (i, c) in cars.indexed)
            ['${i + 1}', c.name, c.plateNumber, '${c.trips.length}', fmtDuration(c.total), c.users.join(', ')],
        ],
        widths: [5, 20, 14, 13, 14, 45],
        center: {0, 2, 3, 4},
      ),
      ReportTable(
        'Rincian perjalanan',
        [
          'No',
          'Berangkat (WIB)',
          'Kembali (WIB)',
          'Durasi',
          'Mobil',
          'Nomor polisi',
          'Pengguna',
          'Tujuan',
          'Keperluan',
          'Penumpang',
          'Kode',
        ],
        [
          for (final (i, t) in trips.indexed)
            [
              '${i + 1}',
              f.format(utcToJakarta(t.startAt)),
              f.format(utcToJakarta(t.endAt)),
              fmtDuration(t.endAt.difference(t.startAt)),
              t.vehicleName,
              t.plateNumber,
              t.organizerName ?? '-',
              t.destination,
              t.purpose,
              '${t.passengerCount}',
              t.code,
            ],
        ],
        widths: [5, 17, 17, 10, 16, 13, 20, 22, 30, 10, 17],
        center: {0, 1, 2, 3, 5, 9, 10},
      ),
    ],
  );
}

final carUsageReportProvider = FutureProvider.autoDispose.family<List<VehicleBooking>, (DateTime, DateTime)>(
  (ref, period) => ref
      .watch(vehiclesRepositoryProvider)
      .usage(jakartaToUtc(period.$1, 0, 0), jakartaToUtc(period.$2.add(const Duration(days: 1)), 0, 0)),
);

/// Super admin: how often and how long each car was used, and by whom, in a chosen period.
class CarUsageReportPage extends ConsumerStatefulWidget {
  const CarUsageReportPage({super.key});

  @override
  ConsumerState<CarUsageReportPage> createState() => _CarUsageReportPageState();
}

class _CarUsageReportPageState extends ConsumerState<CarUsageReportPage> {
  late (DateTime, DateTime) _period = () {
    final t = todayInJakarta();
    return (DateTime(t.year, t.month), DateTime(t.year, t.month + 1, 0)); // this month
  }();

  Future<void> _pickPeriod() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: DateTime(todayInJakarta().year + 1, 12, 31),
      initialDateRange: DateTimeRange(start: _period.$1, end: _period.$2),
      helpText: 'Pilih periode laporan',
    );
    if (picked != null) setState(() => _period = (picked.start, picked.end));
  }

  String get _periodLabel {
    final f = DateFormat('d MMM y', 'id');
    return '${f.format(_period.$1)} – ${f.format(_period.$2)}';
  }

  void _download(List<VehicleBooking> trips, String format) {
    final d = DateFormat('yyyyMMdd');
    exportReport(
      context,
      format,
      'laporan-mobil_${d.format(_period.$1)}-${d.format(_period.$2)}',
      carUsageReport(trips, _periodLabel),
      carUsageCsv(trips),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(carUsageReportProvider(_period));
    final trips = report.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Pemakaian Mobil'),
        actions: [
          DownloadMenu(onSelected: trips == null || trips.isEmpty ? null : (f) => _download(trips, f)),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(carUsageReportProvider(_period).future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: Text(_periodLabel),
                subtitle: const Text('Perjalanan yang disetujui, menurut tanggal berangkat'),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickPeriod,
              ),
            ),
            AsyncSection(
              value: report,
              onRetry: () => ref.invalidate(carUsageReportProvider(_period)),
              builder: (list) => list.isEmpty
                  ? const MessageView(
                      icon: Icons.directions_car_outlined,
                      text: 'Tidak ada pemakaian mobil pada periode ini.',
                    )
                  : _CarReport(trips: list),
            ),
          ],
        ),
      ),
    );
  }
}

class _CarReport extends StatelessWidget {
  const _CarReport({required this.trips});

  final List<VehicleBooking> trips;

  @override
  Widget build(BuildContext context) {
    final cars = summarizeCarUsage(trips);
    final total = cars.fold(Duration.zero, (sum, c) => sum + c.total);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            _Stat(label: 'Mobil', value: '${cars.length}'),
            _Stat(label: 'Perjalanan', value: '${trips.length}'),
            _Stat(label: 'Total waktu', value: fmtDuration(total)),
          ],
        ),
        if (trips.length >= VehiclesRepository.usageLimit)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Data dibatasi ${VehiclesRepository.usageLimit} perjalanan pertama; persempit periode untuk laporan lengkap.',
              style: TextStyle(color: PlnColors.warning),
            ),
          ),
        const SectionTitle('Rekap per mobil'),
        for (final c in cars)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: const Icon(Icons.directions_car_outlined, color: PlnColors.blue),
              title: Text('${c.name} · ${c.plateNumber}'),
              subtitle: Text('${c.trips.length} perjalanan · ${fmtDuration(c.total)} · ${c.users.join(', ')}'),
              children: [
                for (final t in c.trips)
                  ListTile(
                    dense: true,
                    title: Text('${t.destination} · ${t.organizerName ?? '-'}'),
                    subtitle: Text(fmtTrip(t.startAt, t.endAt)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/mobil/${t.id}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "Budi (Operator, 0812…)" per member, for report cells.
String tripMembersText(OfficialTrip t) => [
  for (final m in t.members)
    [m.position, m.phone].nonNulls.isEmpty
        ? m.fullName
        : '${m.fullName} (${[m.position, m.phone].nonNulls.join(', ')})',
].join('; ');

String _pickupText(OfficialTrip t) => t.pickupLocation == null ? '-' : '${t.pickupLocation} (${fmtTime(t.startAt)})';

String tripCsv(List<OfficialTrip> trips) {
  final f = DateFormat('yyyy-MM-dd HH:mm');
  final rows = [
    ['Kode', 'Berangkat', 'Kembali', 'Tujuan', 'Keperluan', 'Pengaju', 'Jumlah orang', 'Anggota', 'Penjemputan'],
    for (final t in trips)
      [
        t.code,
        f.format(utcToJakarta(t.startAt)),
        f.format(utcToJakarta(t.endAt)),
        t.destination,
        t.purpose,
        t.organizerName ?? '-',
        '${t.members.length}',
        tripMembersText(t),
        _pickupText(t),
      ],
  ];
  return rows.map((r) => r.map(_csvCell).join(',')).join('\r\n');
}

/// PDF / Excel content: summary, recap per destination, one row per trip.
Report tripReport(List<OfficialTrip> trips, String period) {
  final f = DateFormat('d MMM y HH:mm', 'id');
  final byDest = <String, List<OfficialTrip>>{};
  for (final t in trips) {
    byDest.putIfAbsent(t.destination, () => []).add(t);
  }
  final people = trips.fold(0, (sum, t) => sum + t.members.length);
  return Report(
    title: 'Laporan Perjalanan Dinas',
    period: period,
    summary: [('Dinas', '${trips.length}'), ('Orang', '$people'), ('Tujuan', '${byDest.length}')],
    tables: [
      ReportTable(
        'Rekap per tujuan',
        ['No', 'Tujuan', 'Jumlah dinas', 'Jumlah orang'],
        [
          for (final (i, e) in byDest.entries.indexed)
            ['${i + 1}', e.key, '${e.value.length}', '${e.value.fold(0, (sum, t) => sum + t.members.length)}'],
        ],
        widths: [5, 35, 14, 14],
        center: {0, 2, 3},
      ),
      ReportTable(
        'Rincian dinas',
        [
          'No',
          'Berangkat (WIB)',
          'Kembali (WIB)',
          'Tujuan',
          'Keperluan',
          'Pengaju',
          'Orang',
          'Anggota',
          'Penjemputan',
          'Kode',
        ],
        [
          for (final (i, t) in trips.indexed)
            [
              '${i + 1}',
              f.format(utcToJakarta(t.startAt)),
              f.format(utcToJakarta(t.endAt)),
              t.destination,
              t.purpose,
              t.organizerName ?? '-',
              '${t.members.length}',
              tripMembersText(t),
              _pickupText(t),
              t.code,
            ],
        ],
        widths: [5, 17, 17, 22, 25, 18, 7, 45, 24, 19],
        center: {0, 1, 2, 6, 9},
      ),
    ],
  );
}

final tripReportProvider = FutureProvider.autoDispose.family<List<OfficialTrip>, (DateTime, DateTime)>(
  (ref, period) => ref
      .watch(tripsRepositoryProvider)
      .approvedBetween(jakartaToUtc(period.$1, 0, 0), jakartaToUtc(period.$2.add(const Duration(days: 1)), 0, 0)),
);

/// Super admin: approved business trips in a chosen period, with members and pickup.
class TripReportPage extends ConsumerStatefulWidget {
  const TripReportPage({super.key});

  @override
  ConsumerState<TripReportPage> createState() => _TripReportPageState();
}

class _TripReportPageState extends ConsumerState<TripReportPage> {
  late (DateTime, DateTime) _period = () {
    final t = todayInJakarta();
    return (DateTime(t.year, t.month), DateTime(t.year, t.month + 1, 0)); // this month
  }();

  Future<void> _pickPeriod() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: DateTime(todayInJakarta().year + 1, 12, 31),
      initialDateRange: DateTimeRange(start: _period.$1, end: _period.$2),
      helpText: 'Pilih periode laporan',
    );
    if (picked != null) setState(() => _period = (picked.start, picked.end));
  }

  String get _periodLabel {
    final f = DateFormat('d MMM y', 'id');
    return '${f.format(_period.$1)} – ${f.format(_period.$2)}';
  }

  void _download(List<OfficialTrip> trips, String format) {
    final d = DateFormat('yyyyMMdd');
    exportReport(
      context,
      format,
      'laporan-dinas_${d.format(_period.$1)}-${d.format(_period.$2)}',
      tripReport(trips, _periodLabel),
      tripCsv(trips),
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(tripReportProvider(_period));
    final trips = report.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Perjalanan Dinas'),
        actions: [
          DownloadMenu(onSelected: trips == null || trips.isEmpty ? null : (f) => _download(trips, f)),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(tripReportProvider(_period).future).then((_) {}, onError: (_) {}),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: Text(_periodLabel),
                subtitle: const Text('Dinas yang disetujui, menurut tanggal berangkat'),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickPeriod,
              ),
            ),
            AsyncSection(
              value: report,
              onRetry: () => ref.invalidate(tripReportProvider(_period)),
              builder: (list) => list.isEmpty
                  ? const MessageView(
                      icon: Icons.luggage_outlined,
                      text: 'Tidak ada perjalanan dinas pada periode ini.',
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _Stat(label: 'Dinas', value: '${list.length}'),
                            _Stat(label: 'Orang', value: '${list.fold(0, (sum, t) => sum + t.members.length)}'),
                            _Stat(label: 'Tujuan', value: '${{for (final t in list) t.destination}.length}'),
                          ],
                        ),
                        if (list.length >= TripsRepository.reportLimit)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              'Data dibatasi ${TripsRepository.reportLimit} dinas pertama; persempit periode untuk laporan lengkap.',
                              style: TextStyle(color: PlnColors.warning),
                            ),
                          ),
                        const SectionTitle('Rincian dinas'),
                        for (final t in list) TripTile(trip: t, showOrganizer: true),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
