import 'package:flutter/material.dart';

/// Mirrors the `status` returned by the `room_availability` RPC.
enum AvailabilityStatus {
  available('Tersedia', Icons.check_circle_outline),
  pending('Menunggu persetujuan', Icons.hourglass_top),
  booked('Dipesan', Icons.event_busy),
  maintenance('Maintenance', Icons.build_outlined),
  unavailable('Tidak tersedia', Icons.block);

  const AvailabilityStatus(this.label, this.icon);

  final String label;
  final IconData icon;

  static AvailabilityStatus parse(String value) => values.firstWhere((s) => s.name == value, orElse: () => unavailable);
}

class RoomAvailability {
  const RoomAvailability({
    required this.roomId,
    required this.name,
    required this.code,
    required this.minCapacity,
    required this.maxCapacity,
    required this.status,
    this.parentResourceId,
    this.reason,
  });

  factory RoomAvailability.fromJson(Map<String, dynamic> json) => RoomAvailability(
    roomId: json['room_id'] as String,
    name: json['room_name'] as String,
    code: json['room_code'] as String,
    parentResourceId: json['parent_resource_id'] as String?,
    minCapacity: json['min_capacity'] as int,
    maxCapacity: json['max_capacity'] as int,
    status: AvailabilityStatus.parse(json['status'] as String),
    reason: json['reason'] as String?,
  );

  final String roomId;
  final String name;
  final String code;
  final String? parentResourceId;
  final int minCapacity;
  final int maxCapacity;
  final AvailabilityStatus status;
  final String? reason;
}
