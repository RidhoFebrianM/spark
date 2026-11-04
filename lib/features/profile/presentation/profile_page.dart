import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/app_failure.dart';
import '../../../core/widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_profile.dart';
import '../../notifications/push.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari SPARK?'),
        content: const Text('Anda perlu masuk lagi untuk memesan ruang.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PlnColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok ?? false) await ref.read(authRepositoryProvider).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final push = ref.watch(pushStatusProvider);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
      children: [
        profile.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text(AppFailure.from(e).message),
            trailing: TextButton(
              onPressed: () => ref.invalidate(currentProfileProvider),
              child: const Text('Coba lagi'),
            ),
          ),
          data: (p) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(profile: p),
              const _Label('Informasi akun'),
              _Group(
                children: [
                  _Row(
                    icon: Icons.badge_outlined,
                    color: PlnColors.blue,
                    label: 'Nomor pegawai',
                    value: p.employeeCode ?? '-',
                  ),
                  _Row(
                    icon: Icons.apartment_outlined,
                    color: PlnColors.success,
                    label: 'Unit kerja',
                    value: p.departmentName ?? '-',
                  ),
                  _Row(
                    icon: Icons.verified_user_outlined,
                    color: PlnColors.warning,
                    label: 'Peran',
                    value: p.roles.map((r) => UserProfile.roleLabels[r] ?? r).join(', '),
                  ),
                ],
              ),
            ],
          ),
        ),
        const _Label('Lainnya'),
        _Group(
          children: [
            _Row(
              icon: Icons.notifications_active_outlined,
              color: PlnColors.blue,
              label: 'Notifikasi HP',
              value: switch (push) {
                'granted' => 'Aktif di perangkat ini',
                'default' => 'Belum aktif · ketuk untuk mengaktifkan',
                'denied' => 'Diblokir · izinkan lewat pengaturan situs browser',
                'ios-install' => 'Install aplikasi dulu, lalu buka dari ikon',
                _ => 'Tidak didukung di browser ini',
              },
              onTap: push == 'default'
                  ? () async {
                      final problem = await ref.read(pushStatusProvider.notifier).enable();
                      if (context.mounted) showSnack(context, problem ?? 'Notifikasi HP aktif.');
                    }
                  : null,
            ),
            _Row(
              icon: Icons.notifications_outlined,
              color: PlnColors.warning,
              label: 'Notifikasi',
              onTap: () => context.push('/notifikasi'),
            ),
            _Row(
              icon: Icons.history,
              color: PlnColors.navy,
              label: 'Riwayat pemesanan',
              onTap: () => context.go('/pemesanan'),
            ),
            _Row(
              icon: Icons.calendar_month_outlined,
              color: PlnColors.success,
              label: 'Jadwal ruangan',
              onTap: () => context.go('/jadwal'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Semantics(
          button: true,
          child: Material(
            color: PlnColors.red.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _signOut(context, ref),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 15),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout, color: PlnColors.red),
                    SizedBox(width: 8),
                    Text(
                      'Keluar',
                      style: TextStyle(color: PlnColors.red, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'SPARK · PT PLN Indonesia Power UBP Kepri',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: PlnColors.muted),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final initials = p.fullName
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF082F4D), PlnColors.navy, PlnColors.blue],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -50,
              top: -60,
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.06)),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 68,
                  height: 68,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: PlnColors.yellow, width: 3),
                  ),
                  child: Text(
                    initials.isEmpty ? '?' : initials,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: PlnColors.navy),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.fullName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                      if (p.departmentName != null)
                        Text(p.departmentName!, style: TextStyle(color: Colors.white.withValues(alpha: 0.75))),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final r in p.roles)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: r == 'super_admin' ? PlnColors.yellow : Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                UserProfile.roleLabels[r] ?? r,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: r == 'super_admin' ? PlnColors.navy : Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: PlnColors.muted, letterSpacing: 0.3),
    ),
  );
}

/// White rounded card with hairline dividers between rows.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PlnColors.border),
    ),
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 64, color: PlnColors.border),
          c,
        ],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.color, required this.label, this.value, this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: value == null
                  ? Text(
                      label,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: PlnColors.ink),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(fontSize: 12, color: PlnColors.muted)),
                        const SizedBox(height: 1),
                        Text(
                          value!,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: PlnColors.ink),
                        ),
                      ],
                    ),
            ),
            if (onTap != null) const Icon(Icons.chevron_right, color: PlnColors.muted),
          ],
        ),
      ),
    ),
  );
}
