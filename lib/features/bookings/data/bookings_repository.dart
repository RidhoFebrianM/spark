import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_failure.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/booking.dart';
import '../domain/booking_draft.dart';

final bookingsRepositoryProvider = Provider<BookingsRepository>(
  (ref) => BookingsRepository(ref.watch(supabaseClientProvider)),
);

final myBookingsProvider = FutureProvider.autoDispose<List<Booking>>(
  (ref) => ref.watch(bookingsRepositoryProvider).myBookings(),
);

final pendingApprovalsProvider = FutureProvider.autoDispose<List<Booking>>(
  (ref) => ref.watch(bookingsRepositoryProvider).pendingApprovals(),
);

final bookingDetailProvider = FutureProvider.autoDispose.family<BookingDetail, String>(
  (ref, id) => ref.watch(bookingsRepositoryProvider).detail(id),
);

final approvalRequiredProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(bookingsRepositoryProvider).approvalRequired(),
);

/// Refresh every booking view after a change (PRD: data must reflect the server after mutations).
void invalidateBookings(WidgetRef ref, [String? id]) {
  ref.invalidate(myBookingsProvider);
  ref.invalidate(pendingApprovalsProvider);
  if (id != null) ref.invalidate(bookingDetailProvider(id));
}

class BookingsRepository {
  BookingsRepository(this._client);

  final SupabaseClient _client;

  static const usageLimit = 1000;

  static const _select = '*, room:rooms(name), organizer:profiles!bookings_organizer_id_fkey(full_name)';

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<List<Booking>> myBookings() => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw AppFailure.sessionExpired;
    final rows = await _client
        .from('bookings')
        .select(_select)
        .eq('organizer_id', uid)
        .order('start_at', ascending: false)
        .limit(100);
    return [for (final r in rows) Booking.fromJson(r)];
  });

  Future<List<Booking>> pendingApprovals() => _guard(() async {
    final rows = await _client
        .from('bookings')
        .select(_select)
        .eq('status', 'pending_approval')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('start_at', ascending: true);
    return [for (final r in rows) Booking.fromJson(r)];
  });

  /// Room usage in [fromUtc, toUtc) for the admin report: bookings that hold (or held) the room.
  // shortcut: one request, capped at PostgREST max rows (1000 on Supabase); paginate with .range() if a period exceeds it.
  Future<List<Booking>> usage(DateTime fromUtc, DateTime toUtc) => _guard(() async {
    final rows = await _client
        .from('bookings')
        .select('$_select, booking_catering(*)')
        .inFilter('status', ['confirmed', 'completed'])
        .gte('start_at', fromUtc.toIso8601String())
        .lt('start_at', toUtc.toIso8601String())
        .order('start_at', ascending: true)
        .limit(usageLimit);
    return [for (final r in rows) Booking.fromJson(r)];
  });

  Future<BookingDetail> detail(String id) => _guard(() async {
    final row = await _client
        .from('bookings')
        .select(
          '$_select, booking_facilities(*), booking_catering(*), booking_transport(*), '
          'booking_approvals(decision, reason, created_at, approver:profiles(full_name)), '
          'booking_attendees(participant_name, position, company, checked_in_at)',
        )
        .eq('id', id)
        .maybeSingle();
    if (row == null) throw const AppFailure('NOT_FOUND', 'Pemesanan tidak ditemukan.');
    return BookingDetail.fromJson(row);
  });

  Future<bool> approvalRequired() => _guard(() async {
    final row = await _client.from('booking_policies').select('approval_required').single();
    return row['approval_required'] as bool;
  });

  /// Returns the new booking id.
  Future<String> create(BookingDraft draft) => _guard(() async {
    final row = await _client.rpc('create_booking', params: draft.toParams()) as Map<String, dynamic>;
    return row['id'] as String;
  });

  Future<void> cancel(String id, String? reason) =>
      _guard(() => _client.rpc('cancel_booking', params: {'p_booking_id': id, 'p_reason': reason}));

  /// Same room; the server re-validates hours, lead time, conflicts and buffers.
  Future<void> reschedule(String id, DateTime startUtc, DateTime endUtc) => _guard(
    () => _client.rpc(
      'reschedule_booking',
      params: {'p_booking_id': id, 'p_start_at': startUtc.toIso8601String(), 'p_end_at': endUtc.toIso8601String()},
    ),
  );

  Future<void> approve(String id) => _guard(() => _client.rpc('approve_booking', params: {'p_booking_id': id}));

  /// Marks one 'in_progress' item ready; [kind] is layout, facility, catering or transport.
  Future<void> confirmPrepItem(String bookingId, String kind, [String? itemId]) => _guard(
    () => _client.rpc('confirm_prep_item', params: {'p_booking_id': bookingId, 'p_kind': kind, 'p_item_id': itemId}),
  );

  Future<void> reject(String id, String reason) =>
      _guard(() => _client.rpc('reject_booking', params: {'p_booking_id': id, 'p_reason': reason}));
}
