import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_failure.dart';
import '../auth/data/auth_repository.dart';
import '../bookings/domain/booking.dart' show BookingStatus;

/// One person in a trip group: typed in by the filer; [profileId] is set only for the filer themself.
/// Same cleanup the server does: drop spaces, dots, dashes and brackets.
String normalizePhone(String raw) => raw.replaceAll(RegExp(r'[\s.()-]'), '');

class TripMember {
  const TripMember({this.profileId, required this.fullName, this.position, this.phone});

  TripMember.fromJson(Map<String, dynamic> j)
    : profileId = j['profile_id'] as String?,
      fullName = j['full_name'] as String,
      position = j['position'] as String?,
      phone = j['phone'] as String?;

  final String? profileId;
  final String fullName;
  final String? position;

  /// Required only for the filer's own row (server checks it); optional for everyone else.
  final String? phone;

  Map<String, dynamic> toJson() => {
    'profile_id': profileId,
    'full_name': fullName.trim(),
    'position': position,
    'phone': phone,
  };
}

class OfficialTrip {
  OfficialTrip.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      code = j['booking_code'] as String,
      organizerId = j['organizer_id'] as String,
      organizerName = (j['organizer'] as Map<String, dynamic>?)?['full_name'] as String?,
      purpose = j['purpose'] as String,
      destination = j['destination'] as String,
      startAt = DateTime.parse(j['start_at'] as String).toUtc(),
      endAt = DateTime.parse(j['end_at'] as String).toUtc(),
      status = BookingStatus.parse(j['status'] as String),
      rejectionReason = j['rejection_reason'] as String?,
      cancellationReason = j['cancellation_reason'] as String?,
      approverName = (j['approver'] as Map<String, dynamic>?)?['full_name'] as String?,
      approvedAt = j['approved_at'] == null ? null : DateTime.parse(j['approved_at'] as String).toUtc(),
      notes = j['notes'] as String?,
      pickupLocation = j['pickup_location'] as String?,
      members = [
        for (final m in [
          ...?j['members'] as List?,
        ]..sort((a, b) => ((a as Map)['sort_order'] as int).compareTo((b as Map)['sort_order'] as int)))
          TripMember.fromJson(m as Map<String, dynamic>),
      ];

  final String id;
  final String code;
  final String organizerId;
  final String? organizerName;
  final String purpose;
  final String destination;
  final DateTime startAt;
  final DateTime endAt;
  final BookingStatus status;
  final String? approverName;
  final DateTime? approvedAt;
  final String? rejectionReason;
  final String? cancellationReason;
  final String? notes;

  /// Null = the group needs no pickup; pickup time is [startAt].
  final String? pickupLocation;
  final List<TripMember> members;
}

final tripsRepositoryProvider = Provider<TripsRepository>((ref) => TripsRepository(ref.watch(supabaseClientProvider)));

final myTripsProvider = FutureProvider.autoDispose<List<OfficialTrip>>(
  (ref) => ref.watch(tripsRepositoryProvider).myTrips(),
);

final pendingTripsProvider = FutureProvider.autoDispose<List<OfficialTrip>>(
  (ref) => ref.watch(tripsRepositoryProvider).pendingApprovals(),
);

final tripProvider = FutureProvider.autoDispose.family<OfficialTrip, String>(
  (ref, id) => ref.watch(tripsRepositoryProvider).detail(id),
);

void invalidateTrips(WidgetRef ref, [String? id]) {
  ref.invalidate(myTripsProvider);
  ref.invalidate(pendingTripsProvider);
  if (id != null) ref.invalidate(tripProvider(id));
}

class TripsRepository {
  TripsRepository(this._client);

  final SupabaseClient _client;

  static const _select =
      '*, organizer:profiles!official_trips_organizer_id_fkey(full_name), '
      'approver:profiles!official_trips_approved_by_fkey(full_name), '
      'members:official_trip_members(profile_id, full_name, position, phone, sort_order)';

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Trips I filed plus trips someone else filed with me as a member.
  Future<List<OfficialTrip>> myTrips() => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw AppFailure.sessionExpired;
    final memberOf = await _client.from('official_trip_members').select('trip_id').eq('profile_id', uid);
    final ids = [for (final r in memberOf) r['trip_id'] as String];
    final rows = await _client
        .from('official_trips')
        .select(_select)
        .or(['organizer_id.eq.$uid', if (ids.isNotEmpty) 'id.in.(${ids.join(',')})'].join(','))
        .order('start_at', ascending: false)
        .limit(100);
    return [for (final r in rows) OfficialTrip.fromJson(r)];
  });

  Future<List<OfficialTrip>> pendingApprovals() => _guard(() async {
    final rows = await _client
        .from('official_trips')
        .select(_select)
        .eq('status', 'pending_approval')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', ascending: true);
    return [for (final r in rows) OfficialTrip.fromJson(r)];
  });

  static const reportLimit = 500;

  /// Approved trips departing in [fromUtc, toUtc), for the admin report.
  Future<List<OfficialTrip>> approvedBetween(DateTime fromUtc, DateTime toUtc) => _guard(() async {
    final rows = await _client
        .from('official_trips')
        .select(_select)
        .inFilter('status', ['confirmed', 'completed'])
        .gte('start_at', fromUtc.toIso8601String())
        .lt('start_at', toUtc.toIso8601String())
        .order('start_at', ascending: true)
        .limit(reportLimit);
    return [for (final r in rows) OfficialTrip.fromJson(r)];
  });

  Future<OfficialTrip> detail(String id) => _guard(() async {
    final row = await _client.from('official_trips').select(_select).eq('id', id).maybeSingle();
    if (row == null) throw const AppFailure('NOT_FOUND', 'Pengajuan dinas tidak ditemukan.');
    return OfficialTrip.fromJson(row);
  });

  /// Returns the new trip id.
  Future<String> create({
    required String purpose,
    required String destination,
    required DateTime startUtc,
    required DateTime endUtc,
    required List<TripMember> members,
    String? notes,
    String? pickupLocation,
  }) => _guard(() async {
    final row = await _client.rpc(
      'create_official_trip',
      params: {
        'p_purpose': purpose.trim(),
        'p_destination': destination.trim(),
        'p_start_at': startUtc.toIso8601String(),
        'p_end_at': endUtc.toIso8601String(),
        'p_members': [for (final m in members) m.toJson()],
        'p_notes': notes,
        'p_pickup_location': pickupLocation,
      },
    ) as Map<String, dynamic>;
    return row['id'] as String;
  });

  Future<void> approve(String id) => _guard(() => _client.rpc('approve_official_trip', params: {'p_trip_id': id}));

  Future<void> reject(String id, String reason) =>
      _guard(() => _client.rpc('reject_official_trip', params: {'p_trip_id': id, 'p_reason': reason}));

  Future<void> cancel(String id, String? reason) =>
      _guard(() => _client.rpc('cancel_official_trip', params: {'p_trip_id': id, 'p_reason': reason}));
}
