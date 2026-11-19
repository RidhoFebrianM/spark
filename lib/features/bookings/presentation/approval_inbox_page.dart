import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets.dart';
import '../../trips/trip_pages.dart';
import '../../trips/trips.dart';
import '../../vehicles/vehicle_pages.dart';
import '../../vehicles/vehicles.dart';
import '../data/bookings_repository.dart';
import '../domain/booking.dart';
import 'booking_card.dart';

/// Pending requests for approvers (PRD 2.2): rooms, cars and business trips. Decisions are made on the detail pages.
class ApprovalInboxPage extends ConsumerWidget {
  const ApprovalInboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Persetujuan')),
    body: RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(pendingApprovalsProvider.future),
        ref.refresh(pendingVehicleBookingsProvider.future),
        ref.refresh(pendingTripsProvider.future),
      ]).then((_) {}, onError: (_) {}),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PendingSections(
            rooms: ref.watch(pendingApprovalsProvider),
            cars: ref.watch(pendingVehicleBookingsProvider),
            trips: ref.watch(pendingTripsProvider),
            showOrganizer: true,
            onRetry: () => ref
              ..invalidate(pendingApprovalsProvider)
              ..invalidate(pendingVehicleBookingsProvider)
              ..invalidate(pendingTripsProvider),
          ),
        ],
      ),
    ),
  );
}

/// Ruangan / Mobil / Dinas lists of pending requests; also used on the employee home for their own requests.
class PendingSections extends StatelessWidget {
  const PendingSections({
    super.key,
    required this.rooms,
    required this.cars,
    required this.trips,
    required this.onRetry,
    this.showOrganizer = false,
  });

  final AsyncValue<List<Booking>> rooms;
  final AsyncValue<List<VehicleBooking>> cars;
  final AsyncValue<List<OfficialTrip>> trips;
  final VoidCallback onRetry;
  final bool showOrganizer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Ruangan'),
      AsyncSection(
        value: rooms,
        onRetry: onRetry,
        builder: (list) => list.isEmpty
            ? const MessageView(icon: Icons.inbox_outlined, text: 'Tidak ada pengajuan ruangan yang menunggu.')
            : Column(
                children: [for (final b in list) BookingCard(booking: b, showOrganizer: showOrganizer)],
              ),
      ),
      const SectionTitle('Mobil'),
      AsyncSection(
        value: cars,
        onRetry: onRetry,
        builder: (list) => list.isEmpty
            ? const MessageView(icon: Icons.directions_car_outlined, text: 'Tidak ada pengajuan mobil yang menunggu.')
            : Column(
                children: [for (final b in list) VehicleBookingTile(booking: b, showOrganizer: showOrganizer)],
              ),
      ),
      const SectionTitle('Dinas'),
      AsyncSection(
        value: trips,
        onRetry: onRetry,
        builder: (list) => list.isEmpty
            ? const MessageView(icon: Icons.luggage_outlined, text: 'Tidak ada pengajuan dinas yang menunggu.')
            : Column(
                children: [for (final t in list) TripTile(trip: t, showOrganizer: showOrganizer)],
              ),
      ),
    ],
  );
}
