import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_dialogs.dart';
import 'online_l10n.dart';
import 'online_order_card.dart';
import 'online_order_drawer.dart';
import '../../pos/presentation/pos_format.dart';

/// Width from which the five columns sit side by side.
const _columnsMinWidth = 1000.0;

/// `/online`: the live board of online orders. New, Preparing, Ready, Out and Done today
/// (tabs on a phone). Tap a card for the detail drawer; Accept, Reject and the rest live there
/// and on the cards. Needs `online.orders`.
class OnlineBoardScreen extends ConsumerStatefulWidget {
  const OnlineBoardScreen({super.key});

  @override
  ConsumerState<OnlineBoardScreen> createState() => _OnlineBoardScreenState();
}

class _OnlineBoardScreenState extends ConsumerState<OnlineBoardScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  BoardColumn _tab = BoardColumn.fresh;
  String? _openId;
  Timer? _ticker;

  /// "Snooze 1 min" hides the new-order alert until then.
  DateTime? _snoozedUntil;

  @override
  void initState() {
    super.initState();
    // The countdown re-reads the clock every second.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _open(OnlineOrderSummary o) {
    setState(() => _openId = o.id);
    _scaffoldKey.currentState?.openEndDrawer();
  }

  String _columnTitle(BoardColumn c) {
    final l = context.onlL10n;
    return switch (c) {
      BoardColumn.fresh => l.onl_col_new,
      BoardColumn.preparing => l.onl_col_preparing,
      BoardColumn.ready => l.onl_col_ready,
      BoardColumn.out => l.onl_col_out,
      BoardColumn.done => l.onl_col_done,
    };
  }

  /// Orders per column. Done today holds finished orders placed today.
  Map<BoardColumn, List<OnlineOrderSummary>> _group(List<OnlineOrderSummary> all, DateTime now) {
    final out = {for (final c in BoardColumn.values) c: <OnlineOrderSummary>[]};
    for (final o in all) {
      final c = boardColumnOf(o.status);
      if (c == BoardColumn.done) {
        final at = o.createdAt?.toLocal();
        if (at != null && (at.year != now.year || at.month != now.month || at.day != now.day)) continue;
      }
      out[c]!.add(o);
    }
    return out;
  }

  Future<void> _simulate(List<OnlineChannel> channels) async {
    final l = context.onlL10n;
    final mock = [for (final c in channels) if (c.isMock && ChannelKinds.isAggregator(c.kind)) c];
    if (mock.isEmpty) return;
    final input = await showSimulateDialog(context, channels: mock);
    if (input == null || !mounted) return;
    try {
      await ref.read(onlineRepositoryProvider).simulateOrder(input);
      refreshOnline(ref);
      if (mounted) showAppToast(context, l.onl_toast_simulated);
    } catch (e) {
      if (mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    ref.watch(onlineLiveProvider);
    final canView = can(ref, Perm.onlineOrders, AccessLevel.view);
    final canAct = can(ref, Perm.onlineOrders, AccessLevel.edit);
    final canManage = can(ref, Perm.onlineManage, AccessLevel.edit);
    final orders = ref.watch(onlineOrdersProvider);
    final channels = ref.watch(onlineChannelsProvider).valueOrNull ?? const <OnlineChannel>[];
    final now = ref.watch(onlineClockProvider)();
    final hasMock = channels.any((c) => c.isMock && ChannelKinds.isAggregator(c.kind));
    final mockKinds = {for (final c in channels) if (c.isMock) c.kind};
    final drawerWidth = MediaQuery.sizeOf(context).width.clamp(300.0, 480.0).toDouble();

    if (!canView) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.onl_no_access)));
    }

    return Scaffold(
      key: _scaffoldKey,
      drawerEnableOpenDragGesture: false,
      endDrawerEnableOpenDragGesture: false,
      endDrawer: Drawer(
        width: drawerWidth,
        child: SafeArea(
          child: _openId == null
              ? const SizedBox.shrink()
              : OnlineOrderDrawer(key: ValueKey('onl-drawer-host-$_openId'), orderId: _openId!, mockKinds: mockKinds),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l.onl_board_title,
              breadcrumb: l.onl_breadcrumb_sales,
              actions: [
                if (hasMock && canManage)
                  AppButton(
                    key: const ValueKey('onl-simulate'),
                    label: l.onl_simulate_order,
                    icon: Icons.science_outlined,
                    onPressed: () => _simulate(channels),
                  ),
                AppButton(
                  key: const ValueKey('onl-refresh'),
                  label: l.onl_refresh,
                  icon: Icons.refresh,
                  variant: AppButtonVariant.ghost,
                  onPressed: () => refreshOnline(ref),
                ),
              ],
            ),
            Expanded(
              child: orders.when(
                skipLoadingOnReload: true,
                loading: () => const DelayedSkeleton(child: SkeletonList()),
                error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => refreshOnline(ref)),
                data: (all) {
                  final groups = _group(all, now);
                  final fresh = groups[BoardColumn.fresh]!;
                  final snoozed = _snoozedUntil != null && now.isBefore(_snoozedUntil!);
                  final alert = fresh.isEmpty || snoozed || !canAct
                      ? null
                      : _NewOrderAlert(
                          order: fresh.first,
                          more: fresh.length - 1,
                          now: now,
                          onOpen: () => _open(fresh.first),
                          onSnooze: () => setState(() => _snoozedUntil = now.add(const Duration(minutes: 1))),
                        );
                  final board = LayoutBuilder(
                    builder: (context, c) {
                      if (c.maxWidth >= _columnsMinWidth) {
                        return Row(
                          key: const ValueKey('onl-columns'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final col in BoardColumn.values)
                              Expanded(
                                child: _Column(
                                  column: col,
                                  title: _columnTitle(col),
                                  orders: groups[col]!,
                                  now: now,
                                  canAct: canAct,
                                  onOpen: _open,
                                ),
                              ),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                            child: AppSegmentedBar(
                              key: const ValueKey('onl-tabs'),
                              maxWidth: double.infinity,
                              segments: [
                                for (final col in BoardColumn.values)
                                  AppSegment(
                                    key: ValueKey('onl-tab-${col.name}'),
                                    label: '${_columnTitle(col)} ${groups[col]!.length}',
                                    selected: col == _tab,
                                    onTap: () => setState(() => _tab = col),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _Column(
                              column: _tab,
                              title: null,
                              orders: groups[_tab]!,
                              now: now,
                              canAct: canAct,
                              onOpen: _open,
                            ),
                          ),
                        ],
                      );
                    },
                  );
                  if (alert == null) return board;
                  return Stack(children: [
                    Positioned.fill(child: board),
                    Positioned(left: t.spacing.md, right: t.spacing.md, bottom: t.spacing.md, child: Center(child: alert)),
                  ]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The loud bar for a new order waiting to be accepted, with Snooze.
class _NewOrderAlert extends StatelessWidget {
  const _NewOrderAlert({required this.order, required this.more, required this.now, required this.onOpen, required this.onSnooze});

  final OnlineOrderSummary order;
  final int more;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final text = [
      'New ${onlKindLabel(l, order.kind)} order',
      formatWire(order.total),
      'accept within ${countdownLabel(order.secondsLeftAt(now))}',
      if (more > 0) '+$more more',
    ].join(' · ');
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const ValueKey('onl-new-alert'),
        color: t.color.background.danger,
        elevation: t.elevation.md,
        borderRadius: BorderRadius.circular(t.radius.lg),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(t.radius.lg),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.notifications_active, color: t.color.content.onAccent),
                SizedBox(width: t.spacing.sm),
                Flexible(
                  child: Text(text,
                      style: TextStyle(color: t.color.content.onAccent, fontWeight: FontWeight.w700)),
                ),
                SizedBox(width: t.spacing.sm),
                AppButton(
                  key: const ValueKey('onl-snooze'),
                  label: 'Snooze 1 min',
                  size: AppControlSize.sm,
                  onPressed: onSnooze,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One column (or the selected tab's list).
class _Column extends StatelessWidget {
  const _Column({
    required this.column,
    required this.title,
    required this.orders,
    required this.now,
    required this.canAct,
    required this.onOpen,
  });

  final BoardColumn column;
  final String? title;
  final List<OnlineOrderSummary> orders;
  final DateTime now;
  final bool canAct;
  final ValueChanged<OnlineOrderSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return ListView(
      key: ValueKey('onl-col-${column.name}'),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
      children: [
        if (title != null)
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.xs, t.spacing.xs, t.spacing.xs, t.spacing.sm),
            child: Row(children: [
              Text(
                '$title · ${orders.length}',
                key: ValueKey('onl-col-title-${column.name}'),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ]),
          ),
        if (orders.isEmpty)
          Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Text(l.onl_col_empty, style: TextStyle(color: t.color.content.muted)),
          ),
        for (final o in orders)
          OnlineOrderCard(key: ValueKey('onl-order-${o.id}'), order: o, now: now, canAct: canAct, onOpen: () => onOpen(o)),
      ],
    );
  }
}
