import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/realtime/offline_poller.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/ui/ui.dart';
import '../data/kds_models.dart';
import '../data/kds_repository.dart';
import '../domain/kds_rules.dart';
import 'kds_providers.dart';

/// `/service/ready`: food and drink waiting for the waiter. Mine and All
/// toggle, overdue cards in red, and a Served button per ticket. Design:
/// MobileStaff "Ready alert & mark served".
class ReadyToServeScreen extends ConsumerStatefulWidget {
  const ReadyToServeScreen({super.key});

  @override
  ConsumerState<ReadyToServeScreen> createState() => _ReadyToServeScreenState();
}

class _ReadyToServeScreenState extends ConsumerState<ReadyToServeScreen> {
  bool _mine = true;
  Timer? _ticker;
  late final OfflinePoller _poller;
  late final ValueListenable<bool> _connected;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
    final client = ref.read(realtimeClientProvider);
    _connected = client.connected;
    _connected.addListener(_onConnectedChanged);
    _poller = OfflinePoller(
      connected: _connected,
      interval: const Duration(seconds: 10),
      refresh: () async => _refresh(),
    )..start();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _poller.stop();
    _connected.removeListener(_onConnectedChanged);
    super.dispose();
  }

  void _onConnectedChanged() {
    if (_connected.value) _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    ref.invalidate(readyItemsProvider(true));
    ref.invalidate(readyItemsProvider(false));
  }

  Future<void> _served(ReadyItem item) async {
    try {
      await ref.read(kdsRepositoryProvider).served(item.ticketId);
    } catch (e) {
      if (mounted) showAppToast(context, kdsErrorMessage(ApiError.from(e)));
    }
    _refresh();
  }

  /// Minutes since the ticket became READY. Uses the device clock.
  static Duration _waiting(ReadyItem item) {
    final readyAt = item.readyAt;
    if (readyAt == null) return Duration(seconds: item.waitingSeconds);
    return DateTime.now().difference(readyAt);
  }

  static String _lineHeadline(ReadyLine line) {
    final variant = line.variantName;
    final base = variant == null || variant.isEmpty ? line.name : '${line.name} $variant';
    return '${line.quantity} × $base';
  }

  static bool _isOverdue(ReadyItem item) => item.overdue || _waiting(item).inMinutes > 5;

  Widget _card(BuildContext context, ReadyItem item, bool canServe) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final overdue = _isOverdue(item);
    final waiting = _waiting(item);
    final minutes = waiting.isNegative ? 0 : waiting.inMinutes;
    final items = [
      for (final line in item.items)
        [_lineHeadline(line), if (line.seat != null) 'seat ${line.seat}'].join(' · '),
    ].join(', ');
    final station = item.station.isEmpty ? '' : '${item.station[0].toUpperCase()}${item.station.substring(1).toLowerCase()}';
    final success = t.color.background.success;
    final card = Container(
      key: ValueKey('ready-card-${item.ticketId}'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(
          color: overdue ? t.color.background.danger : context.pos.cardBorder,
          width: overdue ? t.borderWidth.thick : t.borderWidth.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.placeLabel,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (overdue)
                StatusBadge(
                  key: ValueKey('ready-overdue-${item.ticketId}'),
                  label: 'Waiting $minutes min',
                  tone: StatusTone.danger,
                )
              else
                Text(
                  minutes < 1 ? 'ready now' : 'ready $minutes min',
                  style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(items, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          SizedBox(height: t.spacing.xs),
          Text(
            [
              if (station.isNotEmpty) station,
              item.label,
              if (canServe) 'swipe right to mark served',
            ].join(' · '),
            style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
          ),
          SizedBox(height: t.spacing.sm),
          SizedBox(
            height: ServeTokens.servedButtonHeight,
            child: FilledButton.icon(
              key: ValueKey('ready-served-${item.ticketId}'),
              style: FilledButton.styleFrom(
                backgroundColor: success,
                foregroundColor: t.color.content.onAccent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius.md)),
                textStyle: TextStyle(fontSize: t.typography.body.size, fontWeight: FontWeight.w700),
              ),
              onPressed: canServe ? () => _served(item) : null,
              icon: const Icon(Icons.check),
              label: const Text('Served'),
            ),
          ),
        ],
      ),
    );
    if (!canServe) return card;
    // Swipe right is the one-handed way to clear a card while carrying plates.
    return Dismissible(
      key: ValueKey('ready-swipe-${item.ticketId}'),
      direction: DismissDirection.startToEnd,
      onDismissed: (_) => _served(item),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: t.spacing.lg),
        decoration: BoxDecoration(color: success, borderRadius: BorderRadius.circular(t.radius.lg)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle, color: t.color.content.onAccent),
            SizedBox(width: t.spacing.sm),
            Text('Served', style: TextStyle(color: t.color.content.onAccent, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    ref.listen(realtimeEventProvider(RealtimeEvents.kdsReady), (_, __) => _refresh());

    final canView = can(ref, Perm.kdsBump, AccessLevel.view) ||
        can(ref, Perm.salesOrdersTake, AccessLevel.view);
    final canServe = can(ref, Perm.salesOrdersTake, AccessLevel.edit) ||
        can(ref, Perm.kdsBump, AccessLevel.edit);
    final ready = ref.watch(readyItemsProvider(_mine));
    final mineCount = ref.watch(readyItemsProvider(true)).valueOrNull?.length;
    final allCount = ref.watch(readyItemsProvider(false)).valueOrNull?.length;
    String count(String label, int? n) => n == null ? label : '$label $n';

    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        body: SafeArea(
          child: !canView
              ? const EmptyState(title: "You can't see ready orders on this device.")
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.md, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AppSegmentedBar(
                          key: const ValueKey('ready-filter'),
                          maxWidth: 320,
                          segments: [
                            AppSegment(
                              key: const ValueKey('ready-mine'),
                              label: count('Mine', mineCount),
                              selected: _mine,
                              onTap: () => setState(() => _mine = true),
                            ),
                            AppSegment(
                              key: const ValueKey('ready-all'),
                              label: count('All', allCount),
                              selected: !_mine,
                              onTap: () => setState(() => _mine = false),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ready.when(
                        loading: () => const DelayedSkeleton(child: SkeletonList()),
                        error: (e, _) => ErrorState(
                          message: ApiError.from(e).message,
                          onRetry: _refresh,
                        ),
                        data: (items) {
                          if (items.isEmpty) {
                            return EmptyState(
                              title: _mine ? 'Nothing ready for you' : 'Nothing ready',
                              message: 'Ready orders appear here as the bar and kitchen bump them.',
                            );
                          }
                          return LayoutBuilder(
                            builder: (context, constraints) {
                              // Two columns from tablet width, one on a phone.
                              final inner = constraints.maxWidth - t.spacing.md * 2;
                              final cardWidth = constraints.maxWidth >= ServeTokens.twoColumnFrom
                                  ? (inner - t.spacing.md) / 2
                                  : inner;
                              return SingleChildScrollView(
                                padding: EdgeInsets.all(t.spacing.md),
                                child: Wrap(
                                  spacing: t.spacing.md,
                                  runSpacing: t.spacing.md,
                                  children: [
                                    for (final item in items)
                                      SizedBox(
                                        width: cardWidth,
                                        child: _card(context, item, canServe),
                                      ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
