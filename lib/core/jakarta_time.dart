import 'package:intl/intl.dart';

/// Wall-clock time in Asia/Jakarta (UTC+7, no DST), independent of the device time zone.
// shortcut: fixed UTC+7 matches booking_policies.timezone default; read the policy + use a tz package if another zone is ever configured.
const jakartaOffset = Duration(hours: 7);

DateTime jakartaToUtc(DateTime day, int hour, int minute) =>
    DateTime.utc(day.year, day.month, day.day, hour, minute).subtract(jakartaOffset);

DateTime utcToJakarta(DateTime instant) => instant.toUtc().add(jakartaOffset);

DateTime todayInJakarta() {
  final now = utcToJakarta(DateTime.now());
  return DateTime(now.year, now.month, now.day);
}

/// "09:30" in WIB.
String fmtTime(DateTime instant) => DateFormat('HH:mm').format(utcToJakarta(instant));

/// "Kam, 23 Okt 2026" in WIB.
String fmtDate(DateTime instant) => DateFormat('EEE, d MMM y', 'id').format(utcToJakarta(instant));

/// "Kam, 23 Okt 2026 · 09:00–10:00 WIB".
String fmtRange(DateTime start, DateTime end) => '${fmtDate(start)} · ${fmtTime(start)}–${fmtTime(end)} WIB';
