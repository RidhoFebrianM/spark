import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets.dart';
import '../features/accounts/accounts.dart';
import '../features/auth/data/auth_repository.dart';
import '../features/auth/presentation/login_page.dart';
import '../features/bookings/presentation/approval_inbox_page.dart';
import '../features/bookings/presentation/booking_detail_page.dart';
import '../features/bookings/presentation/booking_wizard_page.dart';
import '../features/bookings/presentation/my_bookings_page.dart';
import '../features/dashboard/home_page.dart';
import '../features/notifications/notifications.dart';
import '../features/profile/presentation/profile_page.dart';
import '../features/reports/usage_report_page.dart';
import '../features/rooms/presentation/room_admin_page.dart';
import '../features/schedule/presentation/schedule_page.dart';
import '../features/trips/trip_pages.dart';
import '../features/vehicles/vehicle_pages.dart';
import 'home_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final authChanged = ValueNotifier(0);
  final sub = auth.changes.listen((_) => authChanged.value++);
  ref.onDispose(() {
    sub.cancel();
    authChanged.dispose();
  });

  GoRoute page(String path, Widget Function(GoRouterState s) build) => GoRoute(path: path, builder: (_, s) => build(s));

  return GoRouter(
    initialLocation: '/beranda',
    refreshListenable: authChanged,
    // Unknown links (old bookmarks, typos) get a way back instead of go_router's English error page.
    errorBuilder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Halaman tidak ditemukan')),
      body: MessageView(
        icon: Icons.link_off,
        text: 'Halaman yang Anda buka tidak ada.',
        action: TextButton(onPressed: () => context.go('/beranda'), child: const Text('Ke Beranda')),
      ),
    ),
    redirect: (_, state) {
      final atLogin = state.matchedLocation == '/login';
      if (!auth.isSignedIn) return atLogin ? null : '/login';
      return atLogin ? '/beranda' : null;
    },
    routes: [
      page('/login', (_) => const LoginPage()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [page('/beranda', (_) => const HomePage())]),
          StatefulShellBranch(routes: [page('/jadwal', (_) => const SchedulePage())]),
          StatefulShellBranch(routes: [page('/pemesanan', (_) => const MyBookingsPage())]),
          StatefulShellBranch(routes: [page('/profil', (_) => const ProfilePage())]),
        ],
      ),
      // Full-screen pages pushed over the tabs.
      page('/pesan', (_) => const BookingWizardPage()),
      page('/booking/:id', (s) => BookingDetailPage(id: s.pathParameters['id']!)),
      page('/persetujuan', (_) => const ApprovalInboxPage()),
      page('/notifikasi', (_) => const NotificationsPage()),
      page('/admin/ruangan', (_) => const RoomAdminListPage()),
      page('/admin/akun', (_) => const AccountsPage()),
      page('/admin/laporan', (_) => const UsageReportPage()),
      page('/admin/laporan-mobil', (_) => const CarUsageReportPage()),
      page('/admin/laporan-dinas', (_) => const TripReportPage()),
      // '/mobil/pesan' before '/mobil/:id' so it is not read as an id.
      // Old list pages: every booking now lives in the Pemesanan tab.
      GoRoute(path: '/mobil', redirect: (_, _) => '/pemesanan'),
      page('/mobil/pesan', (_) => const VehicleBookingFormPage()),
      page('/mobil/:id', (s) => VehicleBookingDetailPage(id: s.pathParameters['id']!)),
      page('/admin/mobil', (_) => const VehicleAdminPage()),
      GoRoute(path: '/dinas', redirect: (_, _) => '/pemesanan'),
      page('/dinas/ajukan', (_) => const TripFormPage()),
      page('/dinas/:id', (s) => TripDetailPage(id: s.pathParameters['id']!)),
      page('/admin/ruangan/:id', (s) => RoomEditPage(id: s.pathParameters['id']!)),
    ],
  );
});
