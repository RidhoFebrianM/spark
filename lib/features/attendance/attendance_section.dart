import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/theme.dart';
import '../../core/download/download.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../bookings/domain/booking.dart';
import 'attendance_pdf.dart';

/// Link in the QR: a light public page (web/hadir.html), not the app, so it opens fast on any phone.
String attendanceLink(String token) => '${Uri.base.origin}/hadir.html?t=$token';

/// "Absensi rapat" on the booking detail, for the organizer and admins of an approved meeting.
class AttendanceSection extends StatelessWidget {
  const AttendanceSection({super.key, required this.detail});

  final BookingDetail detail;

  Future<void> _downloadPdf(BuildContext context) async {
    final logo = (await rootBundle.load('assets/images/logo_pln_ip.png')).buffer.asUint8List();
    final pdf = await buildAttendancePdf(detail, logo: logo);
    final ok = downloadBytes('daftar-hadir_${detail.booking.code}.pdf', pdf, 'application/pdf');
    if (!ok && context.mounted) showSnack(context, 'Unduh PDF hanya tersedia di versi web.');
  }

  @override
  Widget build(BuildContext context) {
    final b = detail.booking;
    final list = detail.attendees;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Absensi rapat', trailing: Text('${list.length} hadir')),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'QR aktif ${fmtTime(b.attendanceOpensAt)} WIB s.d. 24 jam setelah rapat mulai. '
                  'Tampilkan di proyektor atau bagikan ke peserta; peserta mengisi nama, jabatan, dan perusahaan.',
                  style: const TextStyle(color: PlnColors.muted),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => AttendanceQrPage(booking: b))),
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Tampilkan QR absensi'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _downloadPdf(context),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Unduh daftar hadir (PDF)'),
                ),
              ],
            ),
          ),
        ),
        if (list.isNotEmpty)
          Card(
            child: Column(
              children: [
                for (final (i, a) in list.indexed)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
                    title: Text(a.name),
                    subtitle: Text('${a.position} · ${a.company}'),
                    trailing: a.checkedInAt == null ? null : Text('${fmtTime(a.checkedInAt!)} WIB'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Full-screen QR, large enough for a projector.
class AttendanceQrPage extends StatelessWidget {
  const AttendanceQrPage({super.key, required this.booking});

  final Booking booking;

  Future<void> _downloadImage(BuildContext context, String link) async {
    final image = await QrPainter(
      data: link,
      version: QrVersions.auto,
      gapless: true,
    ).toImageData(1024, format: ui.ImageByteFormat.png);
    // The painter draws on transparency; most chat apps show that as black, so put it on white.
    final ok = image != null && downloadBytes('qr-absensi_${booking.code}.png', await _onWhite(image), 'image/png');
    if (!ok && context.mounted) showSnack(context, 'Unduh gambar hanya tersedia di versi web.');
  }

  @override
  Widget build(BuildContext context) {
    final link = attendanceLink(booking.attendanceToken!);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: const Text('QR Absensi')),
      body: LayoutBuilder(
        builder: (context, box) {
          final size = (box.biggest.shortestSide - 64).clamp(180.0, 560.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  booking.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: PlnColors.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  '${booking.roomName} · ${fmtRange(booking.startAt, booking.endAt)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: PlnColors.muted),
                ),
                const SizedBox(height: 20),
                Semantics(
                  label: 'Kode QR absensi',
                  child: QrImageView(data: link, size: size, backgroundColor: Colors.white),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Pindai dengan kamera HP atau Google Lens, lalu isi nama, jabatan, dan perusahaan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Absensi dibuka ${fmtTime(booking.attendanceOpensAt)} WIB s.d. ${fmtDate(booking.attendanceClosesAt)} ${fmtTime(booking.attendanceClosesAt)} WIB',
                  style: const TextStyle(color: PlnColors.muted),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: link));
                        if (context.mounted) showSnack(context, 'Link absensi disalin.');
                      },
                      icon: const Icon(Icons.link),
                      label: const Text('Salin link'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _downloadImage(context, link),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Unduh gambar QR'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

Future<Uint8List> _onWhite(ByteData png) async {
  final codec = await ui.instantiateImageCodec(png.buffer.asUint8List());
  final qr = (await codec.getNextFrame()).image;
  const pad = 48.0;
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(Rect.fromLTWH(0, 0, qr.width + pad * 2, qr.height + pad * 2), Paint()..color = Colors.white)
    ..drawImage(qr, const Offset(pad, pad), Paint());
  final out = await recorder.endRecording().toImage(qr.width + 96, qr.height + 96);
  return (await out.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}
