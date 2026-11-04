import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets.dart';
import '../../vehicles/vehicle_pages.dart';
import '../../vehicles/vehicles.dart';
import '../data/bookings_repository.dart';
import 'booking_card.dart';

/// Pending requests for approvers (PRD 2.2): rooms and cars. Decisions are made on the detail pages.
class ApprovalInboxPage extends ConsumerWidget {
  const ApprovalInboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Persetujuan')),
    body: RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(pendingApprovalsProvider.future),
        ref.refresh(pendingVehicleBookingsProvider.future),
      ]).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionTitle('Ruangan'),
          AsyncSection(
            value: ref.watch(pendingApprovalsProvider),
            onRetry: () => ref.invalidate(pendingApprovalsProvider),
            builder: (list) => list.isEmpty
                ? const MessageView(icon: Icons.inbox_outlined, text: 'Tidak ada pengajuan ruangan yang menunggu.')
                : Column(children: [for (final b in list) BookingCard(booking: b, showOrganizer: true)]),
          ),
          const SectionTitle('Mobil'),
          AsyncSection(
            value: ref.watch(pendingVehicleBookingsProvider),
            onRetry: () => ref.invalidate(pendingVehicleBookingsProvider),
            builder: (list) => list.isEmpty
                ? const MessageView(
                    icon: Icons.directions_car_outlined,
                    text: 'Tidak ada pengajuan mobil yang menunggu.',
                  )
                : Column(children: [for (final b in list) VehicleBookingTile(booking: b, showOrganizer: true)]),
          ),
        ],
      ),
    ),
  );
}
