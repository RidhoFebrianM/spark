import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_failure.dart';
import '../../core/push/push_device.dart';
import '../auth/data/auth_repository.dart';

/// Phone-notification state of this device: 'default' | 'granted' | 'denied' | 'unsupported' | 'ios-install'.
final pushStatusProvider = NotifierProvider<PushStatus, String>(PushStatus.new);

class PushStatus extends Notifier<String> {
  @override
  String build() => pushStatus();

  /// Turns notifications on for this device (call from a tap). Returns a message to show when it didn't work.
  Future<String?> enable() async {
    final result = await enablePushOnDevice();
    state = pushStatus();
    if (!result.startsWith('{')) {
      return switch (result) {
        'denied' => 'Izin notifikasi ditolak. Aktifkan lewat pengaturan situs di browser.',
        'ios-install' => 'Di iPhone, install aplikasi dulu lalu buka dari ikon di layar utama.',
        'unsupported' => 'Browser ini tidak mendukung notifikasi.',
        _ => 'Notifikasi belum diaktifkan.',
      };
    }
    try {
      await saveSubscription(ref.read(supabaseClientProvider), result);
    } catch (e) {
      return AppFailure.from(e).message;
    }
    return null;
  }
}

Future<void> saveSubscription(SupabaseClient client, String json) {
  final sub = jsonDecode(json) as Map<String, dynamic>;
  final keys = sub['keys'] as Map<String, dynamic>;
  return client.rpc(
    'save_push_subscription',
    params: {'p_endpoint': sub['endpoint'], 'p_p256dh': keys['p256dh'], 'p_auth': keys['auth']},
  );
}

/// After sign-in, re-attaches this device's existing subscription to the signed-in user
/// (another account may have used the device before). Best effort.
final pushSyncProvider = FutureProvider<void>((ref) async {
  if (await ref.watch(currentUserIdProvider.future) == null) return;
  try {
    final json = await currentPushSubscription();
    if (json.isNotEmpty) await saveSubscription(ref.read(supabaseClientProvider), json);
  } catch (_) {}
});
