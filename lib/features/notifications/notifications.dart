import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/app_failure.dart';
import '../../core/jakarta_time.dart';
import '../../core/widgets.dart';
import '../auth/data/auth_repository.dart';

class AppNotification {
  AppNotification.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      title = j['title'] as String,
      body = j['body'] as String,
      bookingId = j['related_booking_id'] as String?,
      read = j['read_at'] != null,
      createdAt = DateTime.parse(j['created_at'] as String).toUtc();

  final String id;
  final String title;
  final String body;
  final String? bookingId;
  final bool read;
  final DateTime createdAt;
}

/// In-app notifications (PRD 6). RLS limits rows to the current user.
final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  try {
    final rows = await ref
        .watch(supabaseClientProvider)
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return [for (final r in rows) AppNotification.fromJson(r)];
  } catch (e) {
    throw AppFailure.from(e);
  }
});

Future<void> markNotificationsRead(WidgetRef ref, {String? id}) async {
  try {
    var q = ref
        .read(supabaseClientProvider)
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .isFilter('read_at', null);
    if (id != null) q = q.eq('id', id);
    await q;
  } catch (_) {
    // Marking read is best-effort; the list still shows the server state after refresh.
  }
  ref.invalidate(notificationsProvider);
}

/// App-bar bell with unread count.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(notificationsProvider).value?.where((n) => !n.read).length ?? 0;
    return IconButton(
      tooltip: 'Notifikasi',
      onPressed: () => context.push('/notifikasi'),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: PlnColors.red,
        textColor: Colors.white,
        label: Text('$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('Notifikasi'),
      actions: [TextButton(onPressed: () => markNotificationsRead(ref), child: const Text('Tandai dibaca'))],
    ),
    body: RefreshIndicator(
      onRefresh: () => ref.refresh(notificationsProvider.future).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AsyncSection(
            value: ref.watch(notificationsProvider),
            onRetry: () => ref.invalidate(notificationsProvider),
            builder: (list) => list.isEmpty
                ? const MessageView(icon: Icons.notifications_none, text: 'Belum ada notifikasi.')
                : Column(
                    children: [
                      for (final n in list)
                        Card(
                          color: n.read ? null : PlnColors.yellow.withValues(alpha: 0.12),
                          child: ListTile(
                            leading: Icon(
                              n.read ? Icons.notifications_none : Icons.notifications_active,
                              color: PlnColors.blue,
                            ),
                            title: Text(n.title, style: TextStyle(fontWeight: n.read ? null : FontWeight.w700)),
                            subtitle: Text('${n.body}\n${fmtDate(n.createdAt)} ${fmtTime(n.createdAt)} WIB'),
                            isThreeLine: true,
                            onTap: () {
                              if (!n.read) markNotificationsRead(ref, id: n.id);
                              if (n.bookingId != null) context.push('/booking/${n.bookingId}');
                            },
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
}
