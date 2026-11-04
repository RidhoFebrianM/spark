import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/data/auth_repository.dart';
import '../features/auth/domain/user_profile.dart';
import '../features/notifications/notifications.dart';
import '../features/notifications/push.dart';
import 'theme.dart';

/// Same layout as the warehouse-inventory shell: sidebar on wide screens,
/// white top bar + bottom navigation on phones; notifications from the top bar (PRD 8.2).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // One icon per menu; the active one only changes color, as in warehouse-inventory.
  static const _menus = [
    (icon: Icons.home_outlined, label: 'Beranda'),
    (icon: Icons.calendar_month_outlined, label: 'Jadwal'),
    (icon: Icons.event_note_outlined, label: 'Pemesanan'),
    (icon: Icons.person_outline, label: 'Profil'),
  ];

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushSyncProvider); // keep this device's phone notifications tied to the signed-in user
    void signOut() => ref.read(authRepositoryProvider).signOut();

    // Tailwind `lg` breakpoint, as in warehouse-inventory.
    if (MediaQuery.sizeOf(context).width >= 1024) {
      return Row(
        children: [
          _Sidebar(current: shell.currentIndex, onSelect: _go, onSignOut: signOut),
          Expanded(
            child: Scaffold(
              appBar: AppBar(
                automaticallyImplyLeading: false,
                title: Text(_menus[shell.currentIndex].label),
                actions: const [NotificationBell(), SizedBox(width: 16)],
              ),
              body: shell,
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Align(alignment: Alignment.centerLeft, child: _Logo(height: 40)),
        actions: [
          const NotificationBell(),
          TextButton.icon(
            onPressed: signOut,
            style: TextButton.styleFrom(foregroundColor: PlnColors.muted),
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Keluar'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: shell,
      // Pages scroll under the floating glass bar; Scaffold reports its height as bottom padding.
      extendBody: true,
      bottomNavigationBar: _LiquidNav(current: shell.currentIndex, onSelect: _go),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.height});

  final double height;

  // The logo has a white background, so it sits directly on the white bars.
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/images/logo_spark_pln.jpg', height: height, semanticLabel: 'SPARK x PLN Indonesia Power');
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.current, required this.onSelect, required this.onSignOut});

  final int current;
  final ValueChanged<int> onSelect;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).value;
    final name = profile?.fullName ?? '…';
    return Material(
      color: Colors.white,
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          border: Border(right: BorderSide(color: PlnColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 24),
              child: Align(alignment: Alignment.centerLeft, child: _Logo(height: 56)),
            ),
            for (final (i, m) in HomeShell._menus.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _SideItem(icon: m.icon, label: m.label, active: i == current, onTap: () => onSelect(i)),
              ),
            const Spacer(),
            const Divider(height: 1, color: PlnColors.border),
            const SizedBox(height: 16),
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: PlnColors.border,
                  foregroundColor: PlnColors.ink,
                  child: Text(
                    name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: PlnColors.ink),
                      ),
                      Text(
                        profile?.roles.map((r) => UserProfile.roleLabels[r] ?? r).join(', ') ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: PlnColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Keluar',
                  onPressed: onSignOut,
                  color: PlnColors.muted,
                  icon: const Icon(Icons.logout, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.icon, required this.label, required this.active, required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? PlnColors.navy : PlnColors.muted;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? PlnColors.blue.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          hoverColor: PlnColors.background,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating "liquid" bar: capsule over the content, with an active bubble that
/// stretches while it slides to the new tab.
class _LiquidNav extends StatelessWidget {
  const _LiquidNav({required this.current, required this.onSelect});

  final int current;
  final ValueChanged<int> onSelect;

  static const _height = 64.0;
  static const _inset = 6.0;

  @override
  Widget build(BuildContext context) {
    final n = HomeShell._menus.length;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        // No BackdropFilter: any blur made scrolling stutter on phones (web), so the capsule is near-opaque
        // and isolated in its own layer so scrolling content never repaints it.
        child: RepaintBoundary(
          child: Container(
            height: _height,
            padding: const EdgeInsets.all(_inset),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_height / 2),
              color: Colors.white.withValues(alpha: 0.97),
              border: Border.all(color: PlnColors.border),
              boxShadow: [
                BoxShadow(color: PlnColors.navy.withValues(alpha: 0.14), blurRadius: 16, offset: const Offset(0, 6)),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final slot = box.maxWidth / n;
                return TweenAnimationBuilder<double>(
                  tween: Tween(end: current.toDouble()),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (context, x, _) {
                    // 0 at rest, 0.5 halfway between tabs: the bubble widens mid-flight like a droplet.
                    final travel = (x - x.round()).abs();
                    final w = math.min(slot * (1 + 0.9 * travel), box.maxWidth);
                    final left = (slot * x + (slot - w) / 2).clamp(0.0, box.maxWidth - w);
                    return Stack(
                      children: [
                        Positioned(
                          left: left,
                          top: 0,
                          bottom: 0,
                          width: w,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(_height / 2),
                              color: PlnColors.blue.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final (i, m) in HomeShell._menus.indexed)
                              Expanded(
                                child: _LiquidItem(
                                  icon: m.icon,
                                  label: m.label,
                                  active: i == current,
                                  onTap: () => onSelect(i),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidItem extends StatelessWidget {
  const _LiquidItem({required this.icon, required this.label, required this.active, required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? PlnColors.blue : PlnColors.muted;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: active ? 1.0 : 0.94,
          duration: const Duration(milliseconds: 250),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.w600 : FontWeight.w500, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
