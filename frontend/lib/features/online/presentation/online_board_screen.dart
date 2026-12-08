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
                  return LayoutBuilder(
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
                            child: _Tabs(
                              selected: _tab,
                              labels: {for (final col in BoardColumn.values) col: '${_columnTitle(col)} · ${groups[col]!.length}'},
                              onSelect: (col) => setState(() => _tab = col),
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
                },
              ),
            ),
          ],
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
            child: Text(
              '$title · ${orders.length}',
              key: ValueKey('onl-col-title-${column.name}'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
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

/// Phone tab bar: the five columns with their counts.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.labels, required this.onSelect});

  final BoardColumn selected;
  final Map<BoardColumn, String> labels;
  final ValueChanged<BoardColumn> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final col in BoardColumn.values)
              InkWell(
                key: ValueKey('onl-tab-${col.name}'),
                onTap: () => onSelect(col),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: col == selected ? t.color.border.accent : Colors.transparent,
                        width: t.borderWidth.thick,
                      ),
                    ),
                  ),
                  child: Text(
                    labels[col]!,
                    style: TextStyle(
                      fontWeight: col == selected ? FontWeight.w600 : FontWeight.w500,
                      color: col == selected ? t.color.content.primary : t.color.content.secondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
