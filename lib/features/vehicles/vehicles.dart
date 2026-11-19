import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_failure.dart';
import '../../core/jakarta_time.dart';
import '../auth/data/auth_repository.dart';
import '../bookings/domain/booking.dart' show BookingStatus;

class Vehicle {
  Vehicle.fromJson(Map<String, dynamic> j)
    : id = (j['id'] ?? j['vehicle_id']) as String,
      name = j['name'] as String,
      plateNumber = j['plate_number'] as String,
      seatCapacity = j['seat_capacity'] as int,
      isActive = j['is_active'] as bool? ?? true,
      notes = j['notes'] as String?,
      availability = j['status'] as String?;

  final String id;
  final String name;
  final String plateNumber;
  final int seatCapacity;
  final bool isActive;
  final String? notes;

  /// Only from `vehicle_availability`: available, pending or booked.
  final String? availability;
}

class VehicleBooking {
  VehicleBooking.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      code = j['booking_code'] as String,
      organizerId = j['organizer_id'] as String,
      organizerName = (j['organizer'] as Map<String, dynamic>?)?['full_name'] as String?,
      vehicleName = (j['vehicle'] as Map<String, dynamic>?)?['name'] as String? ?? '-',
      plateNumber = (j['vehicle'] as Map<String, dynamic>?)?['plate_number'] as String? ?? '',
      purpose = j['purpose'] as String,
      destination = j['destination'] as String,
      passengerCount = j['passenger_count'] as int,
      startAt = DateTime.parse(j['start_at'] as String).toUtc(),
      endAt = DateTime.parse(j['end_at'] as String).toUtc(),
      status = BookingStatus.parse(j['status'] as String),
      rejectionReason = j['rejection_reason'] as String?,
      cancellationReason = j['cancellation_reason'] as String?,
      approverName = (j['approver'] as Map<String, dynamic>?)?['full_name'] as String?,
      approvedAt = j['approved_at'] == null ? null : DateTime.parse(j['approved_at'] as String).toUtc(),
      notes = j['notes'] as String?;

  final String id;
  final String code;
  final String organizerId;
  final String? organizerName;
  final String vehicleName;
  final String plateNumber;
  final String purpose;
  final String destination;
  final int passengerCount;
  final DateTime startAt;
  final DateTime endAt;
  final BookingStatus status;
  final String? approverName;
  final DateTime? approvedAt;
  final String? rejectionReason;
  final String? cancellationReason;
  final String? notes;
}

/// "Kam, 23 Okt 2026 · 08:00–17:00 WIB", or both dates when the trip spans several days.
String fmtTrip(DateTime start, DateTime end) => fmtDate(start) == fmtDate(end)
    ? fmtRange(start, end)
    : '${fmtDate(start)} ${fmtTime(start)} – ${fmtDate(end)} ${fmtTime(end)} WIB';

final vehiclesRepositoryProvider = Provider<VehiclesRepository>(
  (ref) => VehiclesRepository(ref.watch(supabaseClientProvider)),
);

final myVehicleBookingsProvider = FutureProvider.autoDispose<List<VehicleBooking>>(
  (ref) => ref.watch(vehiclesRepositoryProvider).myBookings(),
);

final pendingVehicleBookingsProvider = FutureProvider.autoDispose<List<VehicleBooking>>(
  (ref) => ref.watch(vehiclesRepositoryProvider).pendingApprovals(),
);

final vehicleBookingProvider = FutureProvider.autoDispose.family<VehicleBooking, String>(
  (ref, id) => ref.watch(vehiclesRepositoryProvider).detail(id),
);

/// Car status over one Jakarta calendar day (Jadwal tab).
final vehicleDayProvider = FutureProvider.autoDispose.family<List<Vehicle>, DateTime>((ref, day) {
  final from = jakartaToUtc(day, 0, 0);
  return ref.watch(vehiclesRepositoryProvider).availability(from, from.add(const Duration(days: 1)));
});

/// Car status at this moment (Beranda).
final vehiclesNowProvider = FutureProvider.autoDispose<List<Vehicle>>((ref) {
  final now = DateTime.now().toUtc();
  return ref.watch(vehiclesRepositoryProvider).availability(now, now.add(const Duration(minutes: 1)));
});

final allVehiclesProvider = FutureProvider.autoDispose<List<Vehicle>>(
  (ref) => ref.watch(vehiclesRepositoryProvider).all(),
);

void invalidateVehicleBookings(WidgetRef ref, [String? id]) {
  ref.invalidate(myVehicleBookingsProvider);
  ref.invalidate(pendingVehicleBookingsProvider);
  if (id != null) ref.invalidate(vehicleBookingProvider(id));
}

class VehiclesRepository {
  VehiclesRepository(this._client);

  final SupabaseClient _client;

  static const _select =
      '*, vehicle:vehicles(name, plate_number), organizer:profiles!vehicle_bookings_organizer_id_fkey(full_name), '
      'approver:profiles!vehicle_bookings_approved_by_fkey(full_name)';

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<VehicleBooking>> myBookings() => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw AppFailure.sessionExpired;
    final rows = await _client
        .from('vehicle_bookings')
        .select(_select)
        .eq('organizer_id', uid)
        .order('start_at', ascending: false)
        .limit(100);
    return [for (final r in rows) VehicleBooking.fromJson(r)];
  });

  Future<List<VehicleBooking>> pendingApprovals() => _guard(() async {
    final rows = await _client
        .from('vehicle_bookings')
        .select(_select)
        .eq('status', 'pending_approval')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', ascending: true);
    return [for (final r in rows) VehicleBooking.fromJson(r)];
  });

  static const usageLimit = 1000;

  /// Approved trips starting in [fromUtc, toUtc) for the admin report.
  // shortcut: one request, capped at PostgREST max rows (1000 on Supabase); paginate with .range() if a period exceeds it.
  Future<List<VehicleBooking>> usage(DateTime fromUtc, DateTime toUtc) => _guard(() async {
    final rows = await _client
        .from('vehicle_bookings')
        .select(_select)
        .inFilter('status', ['confirmed', 'completed'])
        .gte('start_at', fromUtc.toIso8601String())
        .lt('start_at', toUtc.toIso8601String())
        .order('start_at', ascending: true)
        .limit(usageLimit);
    return [for (final r in rows) VehicleBooking.fromJson(r)];
  });

  Future<VehicleBooking> detail(String id) => _guard(() async {
    final row = await _client.from('vehicle_bookings').select(_select).eq('id', id).maybeSingle();
    if (row == null) throw const AppFailure('NOT_FOUND', 'Pemesanan mobil tidak ditemukan.');
    return VehicleBooking.fromJson(row);
  });

  /// Active cars with their status in the window; other users' trips stay hidden.
  Future<List<Vehicle>> availability(DateTime startUtc, DateTime endUtc) => _guard(() async {
    final rows = await _client.rpc(
      'vehicle_availability',
      params: {'p_start_at': startUtc.toIso8601String(), 'p_end_at': endUtc.toIso8601String()},
    ) as List;
    return [for (final r in rows) Vehicle.fromJson(r as Map<String, dynamic>)];
  });

  /// Returns the new booking id.
  Future<String> create({
    required String vehicleId,
    required String purpose,
    required String destination,
    required DateTime startUtc,
    required DateTime endUtc,
    required int passengers,
    String? notes,
  }) => _guard(() async {
    final row = await _client.rpc(
      'create_vehicle_booking',
      params: {
        'p_vehicle_id': vehicleId,
        'p_purpose': purpose.trim(),
        'p_destination': destination.trim(),
        'p_start_at': startUtc.toIso8601String(),
        'p_end_at': endUtc.toIso8601String(),
        'p_passenger_count': passengers,
        'p_notes': notes,
      },
    ) as Map<String, dynamic>;
    return row['id'] as String;
  });

  Future<void> approve(String id) => _guard(() => _client.rpc('approve_vehicle_booking', params: {'p_booking_id': id}));

  Future<void> reject(String id, String reason) =>
      _guard(() => _client.rpc('reject_vehicle_booking', params: {'p_booking_id': id, 'p_reason': reason}));

  Future<void> cancel(String id, String? reason) =>
      _guard(() => _client.rpc('cancel_vehicle_booking', params: {'p_booking_id': id, 'p_reason': reason}));

  // Fleet admin: RLS lets only super_admin (transport_admin) write.
  Future<List<Vehicle>> all() => _guard(() async {
    final rows = await _client.from('vehicles').select().order('name');
    return [for (final r in rows) Vehicle.fromJson(r)];
  });

  Future<void> save({
    String? id,
    required String name,
    required String plateNumber,
    required int seatCapacity,
    required bool isActive,
  }) => _guard(() async {
    final data = {
      'name': name.trim(),
      'plate_number': plateNumber.trim().toUpperCase(),
      'seat_capacity': seatCapacity,
      'is_active': isActive,
    };
    try {
      if (id == null) {
        await _client.from('vehicles').insert(data);
      } else {
        await _client.from('vehicles').update(data).eq('id', id);
      }
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw const AppFailure('DUPLICATE', 'Nomor polisi sudah terdaftar.');
      rethrow;
    }
  });
}
