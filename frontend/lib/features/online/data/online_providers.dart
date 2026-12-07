import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import 'online_models.dart';
import 'online_repository.dart';

/// Nav id of "Online orders" (nav_registry.dart).
const onlineNavId = 'online';

/// Realtime events of the online channels (PLAN 2.4, 2.5).
abstract final class OnlineRealtimeEvents {
  /// `{ id, status, displayNumber, kind }` on every order change.
  static const order = 'online.order';

  /// A sync job failed for good.
  static const sync = 'online.sync';
}

/// "Now" for countdowns, week ranges and report ranges. Tests override it.
final onlineClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// What plays while a new order waits. Tests override it with a counter.
final onlineSoundProvider = Provider<void Function()>((ref) {
  return () {
    // The platform alert. Ignore a device or browser that has none.
    SystemSound.play(SystemSoundType.alert).catchError((Object _) {});
  };
});

/// True while the alarm is muted (until the next session).
final onlineMutedProvider = StateProvider<bool>((ref) => false);

final onlineChannelsProvider = FutureProvider.autoDispose<List<OnlineChannel>>(
  (ref) => ref.watch(onlineRepositoryProvider).channels(),
);

/// The board's orders: every status, newest first.
final onlineOrdersProvider = FutureProvider.autoDispose<List<OnlineOrderSummary>>(
  (ref) => ref.watch(onlineRepositoryProvider).orders(),
);

final onlineOrderDetailProvider = FutureProvider.autoDispose.family<OnlineOrderDetail, String>(
  (ref, id) => ref.watch(onlineRepositoryProvider).order(id),
);

/// The alert counts behind the banner and the nav badge. Lives as long as the
/// shell, so the banner never flickers on a page change.
final onlineAlertsProvider = FutureProvider<OnlineAlerts>(
  (ref) => ref.watch(onlineRepositoryProvider).alerts(),
);

/// Number on the nav badge and the banner: orders waiting to be accepted.
final onlinePlacedCountProvider = Provider<int>(
  (ref) => ref.watch(onlineAlertsProvider).valueOrNull?.placed ?? 0,
);

final onlineProductsProvider = FutureProvider.autoDispose<List<OnlineProductRef>>(
  (ref) => ref.watch(onlineRepositoryProvider).products(),
);

final onlineUsersProvider = FutureProvider.autoDispose<List<OnlineUserRef>>(
  (ref) => ref.watch(onlineRepositoryProvider).users(),
);

final onlineCredentialsProvider = FutureProvider.autoDispose.family<OnlineCredentials, String>(
  (ref, provider) => ref.watch(onlineRepositoryProvider).credentials(provider),
);

final channelMenuProvider = FutureProvider.autoDispose.family<ChannelMenu, String>(
  (ref, channelId) => ref.watch(onlineRepositoryProvider).menu(channelId),
);

final syncJobsProvider = FutureProvider.autoDispose.family<List<SyncJob>, String>(
  (ref, channelId) => ref.watch(onlineRepositoryProvider).syncJobs(channelId: channelId),
);

final onlineSettlementsProvider = FutureProvider.autoDispose<List<OnlineSettlement>>(
  (ref) => ref.watch(onlineRepositoryProvider).settlements(),
);

/// `from|to` as yyyy-MM-dd.
final channelsReportProvider = FutureProvider.autoDispose.family<ChannelsReport, ({String from, String to})>(
  (ref, range) => ref.watch(onlineRepositoryProvider).channelsReport(from: range.from, to: range.to),
);

/// Refetches the board, the alerts and open drawers after any change.
void refreshOnline(WidgetRef ref) {
  ref.invalidate(onlineOrdersProvider);
  ref.invalidate(onlineAlertsProvider);
  ref.invalidate(onlineOrderDetailProvider);
}

/// Keeps the online data fresh: refetches on `online.order` and `online.sync`, polls every 5 s
/// while the socket is down, and re-reads the alerts every 15 s so the countdown stays honest.
/// Watch it from any widget that shows online data (banner, board). Tests override it with a no-op.
final onlineLiveProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  void refresh() {
    ref.invalidate(onlineOrdersProvider);
    ref.invalidate(onlineAlertsProvider);
    ref.invalidate(onlineOrderDetailProvider);
  }

  final subs = <StreamSubscription<RealtimeEvent>>[
    client.on(OnlineRealtimeEvents.order).listen((_) => refresh()),
    client.on(OnlineRealtimeEvents.sync).listen((_) => ref.invalidate(syncJobsProvider)),
  ];
  final poller = OfflinePoller(
    connected: client.connected,
    interval: const Duration(seconds: 5),
    refresh: () async => refresh(),
  )..start();
  final slow = Timer.periodic(const Duration(seconds: 15), (_) => ref.invalidate(onlineAlertsProvider));
  ref.onDispose(() {
    poller.stop();
    slow.cancel();
    for (final s in subs) {
      s.cancel();
    }
  });
});
