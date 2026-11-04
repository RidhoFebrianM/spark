import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/app_failure.dart';
import '../../../core/push/push_device.dart';
import '../domain/user_profile.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(ref.watch(supabaseClientProvider)));

/// Signed-in user id. Emits only on sign-in/sign-out, not on every token refresh, so dependents don't
/// restart their requests on each auth event.
final currentUserIdProvider = StreamProvider<String?>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  Stream<String?> ids() async* {
    yield auth.userId;
    yield* auth.changes.map((_) => auth.userId);
  }

  return ids().distinct();
});

final currentProfileProvider = FutureProvider<UserProfile>((ref) async {
  await ref.watch(currentUserIdProvider.future);
  return ref.read(authRepositoryProvider).currentProfile();
});

/// Sign-in only: accounts are provisioned by an administrator, there is no public sign-up (PRD 4.1).
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Stream<Object?> get changes => _client.auth.onAuthStateChange;

  bool get isSignedIn => _client.auth.currentSession != null;

  String? get userId => _client.auth.currentUser?.id;

  Future<void> signIn(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(email: email.trim(), password: password);
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  Future<void> signOut() async {
    // Stop this device's phone notifications for this account; best effort, never blocks signing out.
    try {
      final sub = await currentPushSubscription();
      if (sub.isNotEmpty) {
        await _client.rpc('delete_push_subscription', params: {'p_endpoint': jsonDecode(sub)['endpoint']});
      }
    } catch (_) {}
    await _client.auth.signOut();
  }

  Future<UserProfile> currentProfile() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw AppFailure.sessionExpired;
    try {
      final profile = await _client
          .from('profiles')
          .select('full_name, employee_code, departments(name)')
          .eq('id', uid)
          .single();
      final roles = await _client.from('user_roles').select('role').eq('user_id', uid);
      return UserProfile(
        fullName: profile['full_name'] as String,
        employeeCode: profile['employee_code'] as String?,
        departmentName: (profile['departments'] as Map<String, dynamic>?)?['name'] as String?,
        roles: {for (final r in roles) r['role'] as String},
      );
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
