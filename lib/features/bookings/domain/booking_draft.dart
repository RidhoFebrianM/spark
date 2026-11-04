import 'package:flutter/material.dart';

import '../../../core/jakarta_time.dart';

/// Everything the booking wizard collects. Lives in the wizard state, so stepping back keeps the data
/// (PRD 4.4 tahap 8). Validation here is for UX only; the backend re-validates everything.
class BookingDraft {
  String title = '';
  String agenda = '';
  DateTime day = todayInJakarta().add(const Duration(days: 1));
  TimeOfDay start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay end = const TimeOfDay(hour: 10, minute: 0);
  String responsiblePerson = '';

  int? participantCount;
  String participantType = 'internal';
  String meetingMode = 'offline';
  String reference = '';
  String notes = '';

  String? roomId;
  String? roomName;

  String? layoutType;
  String layoutNotes = '';

  /// facility_type -> quantity
  final Map<String, int> facilities = {};
  final Map<String, String> facilityNotes = {};

  /// null = tanpa konsumsi
  String? cateringType;
  int? cateringQuantity;
  TimeOfDay? cateringTime;
  String cateringNotes = '';

  /// Second snack serving with its own time (client request: "Snack 1" and "Snack 2").
  bool snack2 = false;
  int? snack2Quantity;
  TimeOfDay? snack2Time;
  String snack2Notes = '';

  bool get offersSnack2 => cateringType == 'snack' || cateringType == 'snack_lunch';
  bool get hasSnack2 => offersSnack2 && snack2;

  /// Default for Snack 2: halfway through the meeting.
  TimeOfDay get snack2Default {
    final mid = (start.hour * 60 + start.minute + end.hour * 60 + end.minute) ~/ 2;
    return TimeOfDay(hour: mid ~/ 60, minute: mid % 60);
  }

  bool needsPickup = false;
  String guestName = '';
  int guestCount = 1;
  TimeOfDay pickupTime = const TimeOfDay(hour: 8, minute: 0);
  String pickupLocation = '';
  String destination = '';
  String contact = '';
  String transportNotes = '';

  DateTime get startUtc => jakartaToUtc(day, start.hour, start.minute);
  DateTime get endUtc => jakartaToUtc(day, end.hour, end.minute);

  /// Picking another room invalidates room-specific choices.
  void selectRoom(String id, String name) {
    if (id == roomId) return;
    roomId = id;
    roomName = name;
    layoutType = null;
    facilities.clear();
    facilityNotes.clear();
  }

  String? _nullIfBlank(String s) => s.trim().isEmpty ? null : s.trim();

  Map<String, dynamic> toParams() => {
    'p_room_id': roomId,
    'p_title': title.trim(),
    'p_start_at': startUtc.toIso8601String(),
    'p_end_at': endUtc.toIso8601String(),
    'p_participant_count': participantCount,
    'p_agenda': _nullIfBlank(agenda),
    'p_meeting_mode': meetingMode,
    'p_participant_type': participantType,
    'p_responsible_person': _nullIfBlank(responsiblePerson),
    'p_reference': _nullIfBlank(reference),
    'p_notes': _nullIfBlank(notes),
    'p_layout_type': layoutType,
    'p_layout_notes': _nullIfBlank(layoutNotes),
    'p_facilities': [
      for (final e in facilities.entries)
        {'facility_type': e.key, 'quantity': e.value, 'notes': _nullIfBlank(facilityNotes[e.key] ?? '')},
    ],
    'p_catering': cateringType == null
        ? null
        : [
            {
              'catering_type': cateringType,
              'quantity': cateringQuantity ?? participantCount,
              'serving_at': cateringTime == null
                  ? null
                  : jakartaToUtc(day, cateringTime!.hour, cateringTime!.minute).toIso8601String(),
              'notes': _nullIfBlank(cateringNotes),
            },
            if (hasSnack2)
              {
                'catering_type': 'snack',
                'quantity': snack2Quantity ?? participantCount,
                'serving_at': jakartaToUtc(
                  day,
                  (snack2Time ?? snack2Default).hour,
                  (snack2Time ?? snack2Default).minute,
                ).toIso8601String(),
                'notes': _nullIfBlank(snack2Notes),
              },
          ],
    'p_transport': needsPickup
        ? [
            {
              'guest_name': guestName.trim(),
              'guest_count': guestCount,
              // shortcut: pickup is on the meeting day; add a date picker if multi-day pickups are needed.
              'pickup_at': jakartaToUtc(day, pickupTime.hour, pickupTime.minute).toIso8601String(),
              'pickup_location': pickupLocation.trim(),
              'destination': _nullIfBlank(destination),
              'contact_details': _nullIfBlank(contact),
              'notes': _nullIfBlank(transportNotes),
            },
          ]
        : <Map<String, dynamic>>[],
  };
}
