class Room {
  Room.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['name'] as String,
      code = j['code'] as String,
      parentResourceId = j['parent_resource_id'] as String?,
      location = j['location'] as String?,
      minCapacity = j['min_capacity'] as int,
      maxCapacity = j['max_capacity'] as int,
      openHour = _hour(j['open_time'], 7),
      closeHour = _hour(j['close_time'], 17),
      isActive = j['is_active'] as bool? ?? true,
      configurationType = j['configuration_type'] as String? ?? 'standalone',
      allowConcurrentChildren = j['allow_concurrent_children'] as bool? ?? false,
      setupBufferMinutes = j['setup_buffer_minutes'] as int? ?? 0,
      cleanupBufferMinutes = j['cleanup_buffer_minutes'] as int? ?? 0,
      allowedLayouts = [for (final l in j['allowed_layouts'] as List? ?? const []) l as String],
      features = {
        for (final f in j['room_features'] as List? ?? const [])
          (f as Map<String, dynamic>)['feature_type'] as String: f['quantity'] as int,
      };

  final String id;
  final String name;
  final String code;
  final String? parentResourceId;
  final String? location;
  final int minCapacity;
  final int maxCapacity;
  final List<String> allowedLayouts;
  final bool isActive;

  /// standalone | full | partition
  final String configurationType;
  final bool allowConcurrentChildren;
  final int setupBufferMinutes;
  final int cleanupBufferMinutes;

  /// Operating hours as decimal hours in WIB, e.g. 7.5 = 07:30.
  final double openHour;
  final double closeHour;

  static double _hour(Object? v, double fallback) {
    final parts = (v as String?)?.split(':');
    if (parts == null || parts.length < 2) return fallback;
    return int.parse(parts[0]) + int.parse(parts[1]) / 60;
  }

  /// feature_type -> available quantity
  final Map<String, int> features;
}

/// Validates the admin room form; returns a user-facing message or null (mirrors the DB check constraints).
String? roomFormError({
  required int? minCapacity,
  required int? maxCapacity,
  required int openMinutes,
  required int closeMinutes,
  required int? setupBuffer,
  required int? cleanupBuffer,
}) {
  if (minCapacity == null || minCapacity < 1) return 'Kapasitas minimum minimal 1.';
  if (maxCapacity == null || maxCapacity < minCapacity) return 'Kapasitas maksimum harus ≥ kapasitas minimum.';
  if (closeMinutes <= openMinutes) return 'Jam tutup harus setelah jam buka.';
  if (setupBuffer == null || setupBuffer < 0 || cleanupBuffer == null || cleanupBuffer < 0) {
    return 'Buffer tidak boleh negatif.';
  }
  return null;
}

class RoomClosure {
  RoomClosure.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      startAt = DateTime.parse(j['start_at'] as String).toUtc(),
      endAt = DateTime.parse(j['end_at'] as String).toUtc(),
      reason = j['reason'] as String;

  final String id;
  final DateTime startAt;
  final DateTime endAt;
  final String reason;
}

class ScheduleEntry {
  ScheduleEntry.fromJson(Map<String, dynamic> j)
    : roomId = j['room_id'] as String,
      bookingId = j['booking_id'] as String?,
      startAt = DateTime.parse(j['start_at'] as String).toUtc(),
      endAt = DateTime.parse(j['end_at'] as String).toUtc(),
      status = j['status'] as String,
      title = j['title'] as String?,
      bookingCode = j['booking_code'] as String?,
      isMine = j['is_mine'] as bool? ?? false;

  final String roomId;
  final String? bookingId;
  final DateTime startAt;
  final DateTime endAt;

  /// booked | pending | maintenance
  final String status;

  /// Only present when the viewer may see it (own booking, approver, facility admin, closure reason).
  final String? title;
  final String? bookingCode;
  final bool isMine;
}
