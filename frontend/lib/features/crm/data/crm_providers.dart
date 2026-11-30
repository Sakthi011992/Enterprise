import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import 'crm_models.dart';
import 'crm_repository.dart';

/// Nav id of "Customers & bookings" (nav_registry.dart).
const customersNavId = 'customers';

/// One page of the customers list for one filter set.
final crmCustomersProvider = FutureProvider.autoDispose.family<CrmCustomerPage, CrmCustomerQuery>(
  (ref, query) => ref.watch(crmRepositoryProvider).customers(query),
);

final crmCustomerDetailProvider = FutureProvider.autoDispose.family<CrmCustomerDetail, String>(
  (ref, id) => ref.watch(crmRepositoryProvider).detail(id),
);

final crmLedgerProvider = FutureProvider.autoDispose.family<List<CrmLedgerEntry>, String>(
  (ref, id) => ref.watch(crmRepositoryProvider).ledger(id),
);

final crmConfigProvider = FutureProvider.autoDispose<CrmConfig>(
  (ref) => ref.watch(crmRepositoryProvider).config(),
);

/// `GET /orders/:id/loyalty` for the payment screen. Invalidate after a payment.
final orderLoyaltyProvider = FutureProvider.autoDispose.family<OrderLoyalty, String>(
  (ref, orderId) => ref.watch(crmRepositoryProvider).orderLoyalty(orderId),
);

/// `GET /orders/:id/reservation-deposit` for the payment screen.
final reservationDepositProvider = FutureProvider.autoDispose.family<ReservationDeposit, String>(
  (ref, orderId) => ref.watch(crmRepositoryProvider).reservationDeposit(orderId),
);

/// Today's unconfirmed bookings, for the nav badge.
final unconfirmedBookingsProvider = FutureProvider<int>(
  (ref) => ref.watch(crmRepositoryProvider).unconfirmedToday(),
);

/// Number on the nav badge. Zero while loading or when the call fails (a
/// user without the reservations permission gets 403, which shows no badge).
final unconfirmedBookingsCountProvider = Provider<int>(
  (ref) => ref.watch(unconfirmedBookingsProvider).valueOrNull ?? 0,
);

/// Refreshes the badge on `reservation.updated`, polls every 30 s while the
/// socket is down. Watch it from the nav badge only.
final crmLiveProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  void refresh() => ref.invalidate(unconfirmedBookingsProvider);
  final sub = client.on('reservation.updated').listen((_) => refresh());
  final poller = OfflinePoller(
    connected: client.connected,
    interval: const Duration(seconds: 30),
    refresh: () async => refresh(),
  )..start();
  ref.onDispose(() {
    poller.stop();
    sub.cancel();
  });
});
