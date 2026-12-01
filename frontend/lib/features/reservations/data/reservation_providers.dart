import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../floor/data/floor_repository.dart';
import '../domain/reservation_rules.dart';
import 'reservation_models.dart';
import 'reservations_repository.dart';

/// Bookings of one day (`YYYY-MM-DD`). Invalidate the provider itself to
/// refresh every day at once.
final reservationsProvider = FutureProvider.autoDispose.family<List<Reservation>, String>(
  (ref, date) => ref.watch(reservationsRepositoryProvider).list(date: date),
);

/// Today's bookings: the floor plan label, the "Seat reservation" action and
/// the unconfirmed count read this.
final todayReservationsProvider = FutureProvider.autoDispose<List<Reservation>>((ref) {
  final key = reservationDateKey(DateTime.now());
  return ref.watch(reservationsProvider(key).future);
});

/// Today's UNCONFIRMED bookings (the nav badge in the Customers screen).
final unconfirmedTodayCountProvider = Provider.autoDispose<int>((ref) {
  final rows = ref.watch(todayReservationsProvider).valueOrNull ?? const [];
  return rows.where((r) => r.isUnconfirmed).length;
});

/// Slot query: date `YYYY-MM-DD`, party size, optional area.
typedef AvailabilityQuery = (String date, int partySize, String? areaId);

final reservationAvailabilityProvider =
    FutureProvider.autoDispose.family<Availability, AvailabilityQuery>(
  (ref, q) => ref
      .watch(reservationsRepositoryProvider)
      .availability(date: q.$1, partySize: q.$2, areaId: q.$3),
);

final reservationConfigProvider = FutureProvider.autoDispose<ReservationConfig>(
  (ref) => ref.watch(reservationsRepositoryProvider).config(),
);

final reservationAreasProvider = FutureProvider.autoDispose<List<FloorArea>>(
  (ref) => ref.watch(reservationsRepositoryProvider).areas(),
);

/// Tables for the multi-table picker.
final reservationTablesProvider = FutureProvider.autoDispose<List<FloorTable>>(
  (ref) => ref.watch(reservationsRepositoryProvider).tables(),
);

/// Keeps bookings fresh: refetches on `reservation.updated`, polls every 10 s
/// while the socket is down, and refreshes every minute anyway so "hold over"
/// flags stay current. Watch it from any widget that shows bookings.
final reservationsLiveProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  void refresh() {
    ref.invalidate(reservationsProvider);
    ref.invalidate(reservationAvailabilityProvider);
  }

  final sub = client.on(ReservationRealtimeEvents.updated).listen((_) => refresh());
  final poller = OfflinePoller(
    connected: client.connected,
    interval: const Duration(seconds: 10),
    refresh: () async => refresh(),
  )..start();
  final minute = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  ref.onDispose(() {
    poller.stop();
    minute.cancel();
    sub.cancel();
  });
});
