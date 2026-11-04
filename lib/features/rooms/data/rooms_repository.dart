import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_failure.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/room.dart';
import '../domain/room_availability.dart';

final roomsRepositoryProvider = Provider<RoomsRepository>((ref) => RoomsRepository(ref.watch(supabaseClientProvider)));

final roomsProvider = FutureProvider.autoDispose<List<Room>>((ref) => ref.watch(roomsRepositoryProvider).rooms());

/// Every room including inactive ones, for facility admins.
final adminRoomsProvider = FutureProvider.autoDispose<List<Room>>(
  (ref) => ref.watch(roomsRepositoryProvider).rooms(includeInactive: true),
);

final roomClosuresProvider = FutureProvider.autoDispose.family<List<RoomClosure>, String>(
  (ref, roomId) => ref.watch(roomsRepositoryProvider).upcomingClosures(roomId),
);

class RoomsRepository {
  RoomsRepository(this._client);

  final SupabaseClient _client;

  /// Always asks the backend; availability is never computed or cached on the device (PRD 4.2, 8.5).
  Future<List<RoomAvailability>> availability({
    required DateTime startUtc,
    required DateTime endUtc,
    int? participantCount,
  }) async {
    try {
      final rows = await _client.rpc(
        'room_availability',
        params: {
          'p_start_at': startUtc.toIso8601String(),
          'p_end_at': endUtc.toIso8601String(),
          'p_participant_count': participantCount,
        },
      ) as List<dynamic>;
      return [for (final r in rows) RoomAvailability.fromJson(r as Map<String, dynamic>)];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<Room>> rooms({bool includeInactive = false}) async {
    try {
      var query = _client
          .from('rooms')
          .select(
            'id, name, code, parent_resource_id, location, min_capacity, max_capacity, allowed_layouts, open_time, close_time, '
            'is_active, configuration_type, allow_concurrent_children, setup_buffer_minutes, cleanup_buffer_minutes, '
            'room_features(feature_type, quantity)',
          );
      if (!includeInactive) query = query.eq('is_active', true);
      final rows = await query.order('name', ascending: true);
      return [for (final r in rows) Room.fromJson(r)];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  // Admin writes go straight to the tables; RLS limits them to facility_admin and triggers
  // enforce hierarchy/conflict rules (CONFLICT / VALIDATION messages).

  Future<void> updateRoom(String id, Map<String, Object?> values) async {
    try {
      final rows = await _client.from('rooms').update(values).eq('id', id).select('id');
      // RLS filters the row out instead of raising when the user lacks the role.
      if (rows.isEmpty) throw const AppFailure('FORBIDDEN', 'Anda tidak memiliki akses.');
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// feature_type -> quantity; types left out (or 0) are removed.
  // shortcut: upsert + delete are two requests, not one transaction; move into an RPC if partial saves become a problem.
  Future<void> setFeatures(String roomId, Map<String, int> quantities) async {
    final keep = {
      for (final e in quantities.entries)
        if (e.value > 0) e.key: e.value,
    };
    try {
      if (keep.isNotEmpty) {
        await _client.from('room_features').upsert([
          for (final e in keep.entries) {'room_id': roomId, 'feature_type': e.key, 'quantity': e.value},
        ], onConflict: 'room_id,feature_type');
      }
      var delete = _client.from('room_features').delete().eq('room_id', roomId);
      if (keep.isNotEmpty) delete = delete.not('feature_type', 'in', '(${keep.keys.join(',')})');
      await delete;
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<RoomClosure>> upcomingClosures(String roomId) async {
    try {
      final rows = await _client
          .from('room_closures')
          .select('id, start_at, end_at, reason')
          .eq('room_id', roomId)
          .gt('end_at', DateTime.now().toUtc().toIso8601String())
          .order('start_at', ascending: true);
      return [for (final r in rows) RoomClosure.fromJson(r)];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> addClosure(String roomId, DateTime startUtc, DateTime endUtc, String reason) async {
    try {
      await _client.from('room_closures').insert({
        'room_id': roomId,
        'start_at': startUtc.toIso8601String(),
        'end_at': endUtc.toIso8601String(),
        'reason': reason,
      });
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> deleteClosure(String id) async {
    try {
      final rows = await _client.from('room_closures').delete().eq('id', id).select('id');
      if (rows.isEmpty) throw const AppFailure('FORBIDDEN', 'Anda tidak memiliki akses.');
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<ScheduleEntry>> schedule(DateTime fromUtc, DateTime toUtc) async {
    try {
      final rows = await _client.rpc(
        'room_schedule',
        params: {'p_from': fromUtc.toIso8601String(), 'p_to': toUtc.toIso8601String()},
      ) as List<dynamic>;
      return [for (final r in rows) ScheduleEntry.fromJson(r as Map<String, dynamic>)];
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
