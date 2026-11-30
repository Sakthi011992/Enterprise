import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../tabs/data/tabs_models.dart';
import 'queue_models.dart';
import 'queue_repository.dart';

/// Nav id of the Walk-in queue entry (nav_registry.dart).
const queueNavId = 'queue';

/// Today's entries for one `?status=` filter ([QueueFilters]). Invalidate the
/// provider itself to refresh every filter at once.
final queueEntriesProvider = FutureProvider.family<List<QueueEntry>, String>(
  (ref, status) => ref.watch(queueRepositoryProvider).entries(status: status),
);

final queueStatsProvider = FutureProvider<QueueStats>(
  (ref) => ref.watch(queueRepositoryProvider).stats(),
);

/// One suggestion per free table that has a matching party (PLAN 2.6).
final queueSuggestionsProvider = FutureProvider<List<QueueSuggestion>>(
  (ref) => ref.watch(queueRepositoryProvider).suggestions(),
);

final queueConfigProvider = FutureProvider.autoDispose<QueueConfig>(
  (ref) => ref.watch(queueRepositoryProvider).config(),
);

final queueAreasProvider = FutureProvider.autoDispose<List<QueueArea>>(
  (ref) => ref.watch(queueRepositoryProvider).areas(),
);

/// Tables for the seat dialog. Fetched each time the dialog opens.
final queueTablesProvider = FutureProvider.autoDispose<List<QueueTable>>(
  (ref) => ref.watch(queueRepositoryProvider).tables(),
);

/// OPEN bar tabs that are not on a table, for the link-tab picker.
final queueLinkableTabsProvider = FutureProvider.autoDispose<List<TabView>>(
  (ref) => ref.watch(queueRepositoryProvider).linkableTabs(),
);

/// Message log of one entry.
final queueMessagesProvider = FutureProvider.autoDispose.family<List<QueueMessage>, String>(
  (ref, id) => ref.watch(queueRepositoryProvider).messages(id),
);

/// Number on the nav badge: entries that are still in the queue.
final queueActiveCountProvider = Provider<int>(
  (ref) => ref.watch(queueEntriesProvider(QueueFilters.active)).valueOrNull?.length ?? 0,
);

/// Keeps the queue fresh: refetches on `queue.updated`, `queue.suggestion` and
/// `queue.reply`, polls every 5 s while the socket is down, and refreshes
/// every 30 s anyway so "waited" minutes stay current. Watch it from any
/// widget that shows queue data (desk, nav badge).
final queueLiveProvider = Provider<void>((ref) {
  final client = ref.watch(realtimeClientProvider);
  void refresh() {
    ref.invalidate(queueEntriesProvider);
    ref.invalidate(queueStatsProvider);
    ref.invalidate(queueSuggestionsProvider);
  }

  final subs = <StreamSubscription<RealtimeEvent>>[
    for (final e in QueueRealtimeEvents.all) client.on(e).listen((_) => refresh()),
  ];
  final poller = OfflinePoller(
    connected: client.connected,
    interval: const Duration(seconds: 5),
    refresh: () async => refresh(),
  )..start();
  final minute = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  ref.onDispose(() {
    poller.stop();
    minute.cancel();
    for (final s in subs) {
      s.cancel();
    }
  });
});
