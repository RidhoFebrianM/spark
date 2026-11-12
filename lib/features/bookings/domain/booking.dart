import 'package:flutter/material.dart';

import '../../../app/theme.dart';

enum BookingStatus {
  draft('draft', 'Draf', Icons.edit_note, PlnColors.neutral),
  pendingApproval('pending_approval', 'Menunggu persetujuan', Icons.hourglass_top, PlnColors.warning),
  confirmed('confirmed', 'Terkonfirmasi', Icons.check_circle, PlnColors.success),
  rejected('rejected', 'Ditolak', Icons.cancel, PlnColors.red),
  cancelled('cancelled', 'Dibatalkan', Icons.block, PlnColors.neutral),
  completed('completed', 'Selesai', Icons.task_alt, PlnColors.blue),
  noShow('no_show', 'Tidak hadir', Icons.person_off, PlnColors.neutral);

  const BookingStatus(this.value, this.label, this.icon, this.color);

  final String value;
  final String label;
  final IconData icon;
  final Color color;

  bool get isActive => this == pendingApproval || this == confirmed;

  static BookingStatus parse(String v) => values.firstWhere((s) => s.value == v, orElse: () => draft);
}

/// Preparation status of an operational request, separate from the booking status (PRD 4.7).
enum PrepStatus {
  notRequested('not_requested', 'Tidak diminta', PlnColors.neutral),
  pending('pending', 'Menunggu', PlnColors.warning),
  inProgress('in_progress', 'Diproses', PlnColors.blue),
  ready('ready', 'Siap', PlnColors.success),
  completed('completed', 'Selesai', PlnColors.success),
  cancelled('cancelled', 'Dibatalkan', PlnColors.neutral);

  const PrepStatus(this.value, this.label, this.color);

  final String value;
  final String label;
  final Color color;

  static PrepStatus parse(String? v) => values.firstWhere((s) => s.value == v, orElse: () => notRequested);
}

const layoutLabels = {'round_table': 'Round table', 'u_shape': 'U-shape', 'workshop': 'Workshop', 'seminar': 'Seminar'};
const facilityLabels = {
  'pointer': 'Pointer',
  'microphone': 'Mikrofon',
  'speaker': 'Speaker',
  'conference_camera': 'Kamera konferensi (Zoom)',
  'projector': 'Proyektor',
  'tv': 'TV',
};
const facilityIcons = {
  'pointer': Icons.ads_click,
  'microphone': Icons.mic_none,
  'speaker': Icons.speaker_outlined,
  'conference_camera': Icons.videocam_outlined,
  'projector': Icons.cast,
  'tv': Icons.tv,
};
const cateringLabels = {'snack': 'Snack', 'lunch': 'Makan siang', 'snack_lunch': 'Snack & makan siang'};
const meetingModeLabels = {'offline': 'Offline', 'hybrid': 'Hybrid'};
const participantTypeLabels = {'internal': 'Internal', 'external': 'Eksternal', 'mixed': 'Campuran'};

DateTime _ts(Object? v) => DateTime.parse(v as String).toUtc();

// A one-to-one embed comes back as an object, one-to-many as a list; accept both.
List<Map<String, dynamic>> _many(Object? v) => switch (v) {
  final Map<String, dynamic> m => [m],
  final List l => [for (final e in l) e as Map<String, dynamic>],
  _ => const [],
};

class Booking {
  Booking.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      code = j['booking_code'] as String,
      title = j['title'] as String,
      agenda = j['agenda'] as String?,
      organizerId = j['organizer_id'] as String,
      organizerName = (j['organizer'] as Map<String, dynamic>?)?['full_name'] as String?,
      responsiblePerson = j['responsible_person'] as String?,
      roomId = j['room_id'] as String,
      roomName = (j['room'] as Map<String, dynamic>?)?['name'] as String? ?? '-',
      startAt = _ts(j['start_at']),
      endAt = _ts(j['end_at']),
      participantCount = j['participant_count'] as int,
      participantType = j['participant_type'] as String,
      meetingMode = j['meeting_mode'] as String,
      layoutType = j['layout_type'] as String?,
      layoutNotes = j['layout_notes'] as String?,
      layoutStatus = PrepStatus.parse(j['layout_status'] as String?),
      status = BookingStatus.parse(j['status'] as String),
      rejectionReason = j['rejection_reason'] as String?,
      cancellationReason = j['cancellation_reason'] as String?,
      notes = j['notes'] as String?,
      attendanceToken = j['attendance_token'] as String?,
      catering = [for (final c in _many(j['booking_catering'])) CateringRequest.fromJson(c)]
        ..sort((a, b) => a.sequence.compareTo(b.sequence));

  final String id;
  final String code;
  final String title;
  final String? agenda;
  final String organizerId;
  final String? organizerName;
  final String? responsiblePerson;
  final String roomId;
  final String roomName;
  final DateTime startAt;
  final DateTime endAt;
  final int participantCount;
  final String participantType;
  final String meetingMode;
  final String? layoutType;
  final String? layoutNotes;
  final PrepStatus layoutStatus;
  final BookingStatus status;
  final String? rejectionReason;
  final String? cancellationReason;
  final String? notes;

  /// Code in the attendance QR link; readable only by the organizer and admins (RLS).
  final String? attendanceToken;

  /// Up to two servings, ordered ("Snack 1", "Snack 2"); empty unless the query embeds `booking_catering`.
  final List<CateringRequest> catering;

  /// "Snack 1" / "Snack 2" when snack is served twice, otherwise the plain catering label.
  String cateringTitle(CateringRequest c) {
    final label = cateringLabels[c.type] ?? c.type;
    return catering.length > 1 && c.type == 'snack' ? 'Snack ${c.sequence}' : label;
  }

  /// The QR form is open from 15 minutes before the start until 24 hours after (same rule as the server).
  DateTime get attendanceOpensAt => startAt.subtract(const Duration(minutes: 15));
  DateTime get attendanceClosesAt => startAt.add(const Duration(hours: 24));
}

class Attendee {
  Attendee.fromJson(Map<String, dynamic> j)
    : name = j['participant_name'] as String? ?? '-',
      position = j['position'] as String? ?? '-',
      company = j['company'] as String? ?? '-',
      checkedInAt = j['checked_in_at'] == null ? null : _ts(j['checked_in_at']);

  final String name;
  final String position;
  final String company;
  final DateTime? checkedInAt;
}

class FacilityRequest {
  FacilityRequest.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      type = j['facility_type'] as String,
      quantity = j['quantity'] as int,
      notes = j['notes'] as String?,
      status = PrepStatus.parse(j['fulfillment_status'] as String?);

  final String id;
  final String type;
  final int quantity;
  final String? notes;
  final PrepStatus status;
}

class CateringRequest {
  CateringRequest.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      sequence = (j['sequence'] as int?) ?? 1,
      type = j['catering_type'] as String,
      quantity = j['quantity'] as int,
      servingAt = _ts(j['serving_at']),
      notes = j['notes'] as String?,
      status = PrepStatus.parse(j['status'] as String?);

  final String id;
  final int sequence;
  final String type;
  final int quantity;
  final DateTime servingAt;
  final String? notes;
  final PrepStatus status;
}

class TransportRequest {
  TransportRequest.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      guestName = j['guest_name'] as String,
      guestCount = j['guest_count'] as int,
      pickupAt = _ts(j['pickup_at']),
      pickupLocation = j['pickup_location'] as String,
      destination = j['destination'] as String?,
      contact = j['contact_details'] as String?,
      notes = j['notes'] as String?,
      status = PrepStatus.parse(j['status'] as String?);

  final String id;
  final String guestName;
  final int guestCount;
  final DateTime pickupAt;
  final String pickupLocation;
  final String? destination;
  final String? contact;
  final String? notes;
  final PrepStatus status;
}

class ApprovalRecord {
  ApprovalRecord.fromJson(Map<String, dynamic> j)
    : approved = j['decision'] == 'approved',
      reason = j['reason'] as String?,
      approverName = (j['approver'] as Map<String, dynamic>?)?['full_name'] as String? ?? '-',
      createdAt = _ts(j['created_at']);

  final bool approved;
  final String? reason;
  final String approverName;
  final DateTime createdAt;
}

class BookingDetail {
  BookingDetail.fromJson(Map<String, dynamic> j)
    : booking = Booking.fromJson(j),
      facilities = [
        for (final f in j['booking_facilities'] as List? ?? const [])
          FacilityRequest.fromJson(f as Map<String, dynamic>),
      ],
      transport = [
        for (final t in j['booking_transport'] as List? ?? const [])
          TransportRequest.fromJson(t as Map<String, dynamic>),
      ],
      approvals = [
        for (final a in j['booking_approvals'] as List? ?? const []) ApprovalRecord.fromJson(a as Map<String, dynamic>),
      ],
      attendees = [for (final a in _many(j['booking_attendees'])) Attendee.fromJson(a)]
        ..sort((a, b) => (a.checkedInAt ?? DateTime(0)).compareTo(b.checkedInAt ?? DateTime(0)));

  final Booking booking;
  final List<FacilityRequest> facilities;

  List<CateringRequest> get catering => booking.catering;
  final List<TransportRequest> transport;
  final List<ApprovalRecord> approvals;

  /// QR attendance, in arrival order.
  final List<Attendee> attendees;

  String cateringTitle(CateringRequest c) => booking.cateringTitle(c);
}
