import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/entitlements/entitlements_provider.dart'; // phase 11 S-G
import '../../../core/realtime/realtime_client.dart';
import '../../../core/ui/ui.dart';
import '../../accounting/presentation/accounting_l10n.dart';
import '../../crm/data/crm_models.dart';
import '../../crm/data/crm_repository.dart';
import '../../floor/data/floor_repository.dart';
import '../../accounting/presentation/cash_movement_dialog.dart';
import '../../hr/presentation/clock/clock_dialog.dart';
import '../../hr/presentation/me/hr_me_l10n.dart';
import '../../tabs/presentation/open_tab_dialog.dart';
import '../data/offline_queue.dart';
import '../data/pos_models.dart';
import '../data/pos_repository.dart';
import '../data/product_usage.dart';
import 'dialogs/dialog_frame.dart';
import 'dialogs/discount_dialog.dart';
import 'dialogs/modifier_sheet.dart';
import 'dialogs/transfer_dialog.dart';
import 'dialogs/void_dialog.dart';
import 'pos_format.dart';
import 'pos_line_panel.dart';
import 'pos_order_controller.dart';
import 'pos_product_grid.dart';
import 'pos_ticket_panel.dart';
import 'pos_variant_sheet.dart';

/// Route prefix for an order that is still in the offline queue.
const offlineOrderPrefix = 'offline-';

/// Category key for the combos view. Favourites use a null key.
const _combosKey = '__combos__';

/// Wide enough for the side ticket. At or below this width the ticket moves into
/// a bottom sheet (PLAN 1.7, tablet ≤ 1024 px).
const wideLayoutMinWidth = 1025.0;

/// `/pos` (quick start and tables) and `/pos/:orderId` (order workspace).
class PosScreen extends ConsumerWidget {
  const PosScreen({super.key, this.orderId, this.tableId});

  /// An order to open, or null for the quick start.
  final String? orderId;

  /// Quick start only: pre-selects Dine-in and opens this table's guest prompt
  /// once the tables load (`/pos?tableId=...`, wired by the router).
  final String? tableId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An 86 change on any till or the kitchen shows here without a reload.
    ref.listen(realtimeEventProvider(RealtimeEvents.menuItem86), (_, __) {
      ref.invalidate(posMenuProvider);
    });
    final id = orderId;
    final Widget body;
    if (id == null) {
      body = _QuickStart(tableId: tableId);
    } else if (id.startsWith(offlineOrderPrefix)) {
      body = _OfflinePending(offlineId: id.substring(offlineOrderPrefix.length));
    } else {
      body = _OrderWorkspace(orderId: id);
    }
    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(body: SafeArea(child: body)),
    );
  }
}

/// Creates an order. Offline, the request goes to the queue and the user
/// lands on the pending screen. The `offlineId` is set before the first
/// attempt, so a retry never makes a second order.
Future<void> startPosOrder(BuildContext context, WidgetRef ref, CreateOrder body, {String? customerPhone}) async {
  final request = body.offlineId == null ? body.withOfflineId(generateOfflineId()) : body;
  try {
    final order = await ref.read(posRepositoryProvider).createOrder(request);
    final phone = customerPhone?.trim() ?? '';
    if (phone.isNotEmpty) {
      // The bill and WhatsApp receipt go to this number. A failure here must
      // not stop the order, so it only says so.
      try {
        final crm = ref.read(crmRepositoryProvider);
        final customer = await crm.lookup(phone) ?? await crm.create(CrmCustomerInput(phone: phone));
        await crm.setOrderCustomer(order.id, customer.id);
      } catch (_) {
        if (context.mounted) showAppToast(context, "Order started. The customer's number wasn't saved.");
      }
    }
    if (context.mounted) context.go('/pos/${order.id}');
  } catch (e) {
    final err = ApiError.from(e);
    if (!context.mounted) return;
    if (err.isNetwork) {
      final queue = await ref.read(offlineOrderQueueProvider.future);
      final id = await queue.enqueue(request);
      if (context.mounted) context.go('/pos/$offlineOrderPrefix$id');
      return;
    }
    final message = err.code == 'TABLE_OCCUPIED'
        ? 'That table was just taken. Pick another.'
        : err.message;
    showAppToast(context, message);
  }
}

// --- quick start -------------------------------------------------------------

class _QuickStart extends ConsumerStatefulWidget {
  const _QuickStart({this.tableId});

  final String? tableId;

  @override
  ConsumerState<_QuickStart> createState() => _QuickStartState();
}

class _QuickStartState extends ConsumerState<_QuickStart> {
  String _type = OrderTypes.dineIn;
  bool _busy = false;
  String? _areaId;
  final _mobile = TextEditingController();

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  /// Quick takeaway: the mobile is optional and only used for the bill and receipt.
  Future<void> _startTakeaway({required bool withNumber}) async {
    setState(() => _busy = true);
    await startPosOrder(
      context,
      ref,
      const CreateOrder(type: OrderTypes.takeaway),
      customerPhone: withNumber ? _normalisedMobile() : null,
    );
    if (mounted) setState(() => _busy = false);
  }

  /// "98765 43210" or "+91 98765 43210" to "+919876543210".
  String? _normalisedMobile() {
    final digits = _mobile.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    if (digits.length == 10) return '+91$digits';
    return '+$digits';
  }

  Widget _takeawayCard(BuildContext context, {required bool canStart}) {
    final t = context.tokens;
    return Container(
      key: const ValueKey('pos-quick-takeaway'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Quick takeaway', style: Theme.of(context).textTheme.titleSmall),
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('pos-takeaway-mobile'),
            label: 'Customer mobile',
            controller: _mobile,
            hint: '+91 for bill and WhatsApp receipt',
            keyboardType: TextInputType.phone,
            onSubmitted: (_) => canStart && !_busy ? _startTakeaway(withNumber: true) : null,
          ),
          SizedBox(height: t.spacing.sm),
          AppButton(
            key: const ValueKey('pos-takeaway-start'),
            label: 'Start takeaway',
            icon: Icons.shopping_bag_outlined,
            size: AppControlSize.lg,
            variant: AppButtonVariant.primary,
            loading: _busy,
            onPressed: canStart && !_busy ? () => _startTakeaway(withNumber: true) : null,
          ),
          SizedBox(height: t.spacing.xs),
          AppButton(
            key: const ValueKey('pos-takeaway-skip'),
            label: 'Skip, no number',
            variant: AppButtonVariant.ghost,
            onPressed: canStart && !_busy ? () => _startTakeaway(withNumber: false) : null,
          ),
        ],
      ),
    );
  }

  Future<void> _takeawaySheet(bool canStart) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(
          context.tokens.spacing.md,
          0,
          context.tokens.spacing.md,
          MediaQuery.viewInsetsOf(sheet).bottom + context.tokens.spacing.md,
        ),
        child: SafeArea(child: _takeawayCard(sheet, canStart: canStart)),
      ),
    );
  }

  /// Table from the route, until its guest prompt has been opened once.
  String? _pendingTableId;

  @override
  void initState() {
    super.initState();
    _pendingTableId = widget.tableId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openPendingTable(ref.read(posTablesProvider).valueOrNull);
    });
  }

  /// Opens the guest prompt for the pending table, once. Does nothing when the
  /// table is not in the list yet or is not free.
  void _openPendingTable(List<TableView>? tables) {
    final wanted = _pendingTableId;
    if (wanted == null || tables == null) return;
    TableView? match;
    for (final table in tables) {
      if (table.id == wanted) match = table;
    }
    _pendingTableId = null;
    if (match == null) return;
    setState(() => _type = OrderTypes.dineIn);
    _onTable(match);
  }

  Future<void> _startNonTable() async {
    setState(() => _busy = true);
    await startPosOrder(context, ref, CreateOrder(type: _type));
    if (mounted) setState(() => _busy = false);
  }

  /// Paid-in / paid-out of the cash drawer (Phase 7).
  Future<void> _cashInOut() async {
    final done = await showCashMovementDialog(context);
    if (done && mounted) showAppToast(context, context.accL10n.acc_cash_recorded);
  }

  /// Opens a bar tab. The tab's BAR_COUNTER order is the one we go to.
  Future<void> _openTab() async {
    final tab = await showOpenTabDialog(context);
    if (tab == null || !mounted) return;
    context.go('/pos/${tab.orderId}');
  }

  Future<void> _onTable(TableView table) async {
    final order = table.order;
    if (order != null) {
      context.go('/pos/${order.id}');
      return;
    }
    if (!table.isFree) {
      showAppToast(context, '${table.name} is ${tableStatusLabel(table.status).toLowerCase()}.');
      return;
    }
    final covers = await _askCovers(context, table);
    if (covers == null || !mounted) return;
    setState(() => _busy = true);
    await startPosOrder(
      context,
      ref,
      CreateOrder(type: OrderTypes.dineIn, tableId: table.id, covers: covers),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // phase 11 S-G: READ_ONLY subscriptions can't start new orders.
    final canStart = can(ref, Perm.salesOrdersTake, AccessLevel.edit) && ref.watch(canWriteProvider);
    if (_pendingTableId != null) {
      ref.listen<AsyncValue<List<TableView>>>(posTablesProvider, (_, next) {
        _openPendingTable(next.valueOrNull);
      });
    }
    return Padding(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _QuickStartHeader(
            canCashInOut: can(ref, Perm.accountingExpenses, AccessLevel.limited),
            onCashInOut: _cashInOut,
            onRefresh: () => ref.invalidate(posTablesProvider),
          ),
          SizedBox(height: t.spacing.sm),
          const _SyncBanner(offline: false),
          AppSegmentedBar(
            key: const ValueKey('pos-order-types'),
            segments: [
              for (final type in OrderTypes.all)
                AppSegment(
                  key: ValueKey('pos-order-type-$type'),
                  label: OrderTypes.label(type),
                  icon: orderTypeIcon(type),
                  selected: _type == type,
                  onTap: _busy ? null : () => setState(() => _type = type),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final side = box.maxWidth >= QuickStartTokens.sidePanelFrom;
              final main = _type == OrderTypes.dineIn
                  ? _TablesGrid(
                      enabled: canStart && !_busy,
                      onTable: _onTable,
                      areaId: _areaId,
                      onArea: (id) => setState(() => _areaId = id),
                    )
                  : _type == OrderTypes.takeaway && side
                      ? const EmptyState(
                          title: 'Takeaway',
                          message: 'Use Quick takeaway on the right.',
                          icon: Icons.shopping_bag_outlined,
                        )
                      : Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: t.spacing.sm,
                            runSpacing: t.spacing.sm,
                            children: [
                              AppButton(
                                label: 'Start ${OrderTypes.label(_type).toLowerCase()} order',
                                variant: AppButtonVariant.primary,
                                loading: _busy,
                                onPressed: (canStart && !_busy) ? _startNonTable : null,
                              ),
                              if (_type == OrderTypes.barCounter && can(ref, Perm.salesTabOpen, AccessLevel.limited))
                                AppButton(
                                  label: 'Open tab',
                                  icon: Icons.local_bar_outlined,
                                  variant: AppButtonVariant.secondary,
                                  onPressed: (canStart && !_busy) ? _openTab : null,
                                ),
                            ],
                          ),
                        );
              if (!side) {
                return Stack(
                  children: [
                    Positioned.fill(child: main),
                    if (canStart)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: FloatingActionButton.extended(
                          key: const ValueKey('pos-takeaway-fab'),
                          heroTag: 'pos-takeaway',
                          onPressed: _busy ? null : () => _takeawaySheet(canStart),
                          icon: const Icon(Icons.shopping_bag_outlined),
                          label: const Text('Takeaway'),
                        ),
                      ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  SizedBox(width: t.spacing.md),
                  SizedBox(
                    width: QuickStartTokens.sidePanelWidth,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _takeawayCard(context, canStart: canStart),
                          SizedBox(height: t.spacing.md),
                          Container(
                            padding: EdgeInsets.all(t.spacing.md),
                            decoration: BoxDecoration(
                              color: context.pos.card,
                              borderRadius: BorderRadius.circular(t.radius.lg),
                              border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Tap a free table', style: Theme.of(context).textTheme.titleSmall),
                                SizedBox(height: t.spacing.xs),
                                Text(
                                  'Asks how many guests, then opens the order. Tap a busy table to open its bill.',
                                  style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                                ),
                              ],
                            ),
                          ),
                          if (can(ref, Perm.salesTabOpen, AccessLevel.limited)) ...[
                            SizedBox(height: t.spacing.md),
                            AppButton(
                              key: const ValueKey('pos-open-tab'),
                              label: 'Open tab',
                              icon: Icons.local_bar_outlined,
                              variant: AppButtonVariant.secondary,
                              onPressed: (canStart && !_busy) ? _openTab : null,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _TablesGrid extends ConsumerWidget {
  const _TablesGrid({required this.enabled, required this.onTable, required this.areaId, required this.onArea});

  final bool enabled;
  final ValueChanged<TableView> onTable;
  final String? areaId;
  final ValueChanged<String?> onArea;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final tables = ref.watch(posTablesProvider);
    final areas = ref.watch(floorAreasProvider).valueOrNull ?? const <FloorArea>[];
    return tables.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: ApiError.from(e).message,
        onRetry: () => ref.invalidate(posTablesProvider),
      ),
      data: (list) {
        final all = [for (final table in list) if (table.mergedIntoId == null) table];
        if (all.isEmpty) {
          return const EmptyState(
            title: 'No tables yet',
            message: 'Set up areas and tables in Floor setup, or start a takeaway order.',
            icon: Icons.table_restaurant_outlined,
          );
        }
        final used = [for (final a in areas) if (all.any((x) => x.areaId == a.id)) a];
        final area = used.any((a) => a.id == areaId) ? areaId : null;
        final visible = [for (final x in all) if (area == null || x.areaId == area) x];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (used.length > 1) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: AppSegmentedBar(
                  key: const ValueKey('pos-areas'),
                  maxWidth: QuickStartTokens.areaBarWidth,
                  segments: [
                    AppSegment(key: const ValueKey('pos-area-all'), label: 'All', selected: area == null, onTap: () => onArea(null)),
                    for (final a in used)
                      AppSegment(
                        key: ValueKey('pos-area-${a.id}'),
                        label: a.name,
                        selected: area == a.id,
                        onTap: () => onArea(a.id),
                      ),
                  ],
                ),
              ),
              SizedBox(height: t.spacing.sm),
            ],
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final columns = (box.maxWidth / QuickStartTokens.tileMinWidth).floor().clamp(2, 8);
                return GridView.count(
                  crossAxisCount: columns,
                  mainAxisSpacing: t.spacing.sm,
                  crossAxisSpacing: t.spacing.sm,
                  childAspectRatio: QuickStartTokens.tileAspect,
                  padding: EdgeInsets.only(bottom: QuickStartTokens.fabClearance),
                  children: [
                    for (final table in visible)
                      _TableTile(table: table, onTap: enabled ? () => onTable(table) : null),
                  ],
                );
              }),
            ),
          ],
        );
      },
    );
  }
}

/// One table: free tables say so; busy ones show time seated, spend and server.
class _TableTile extends StatelessWidget {
  const _TableTile({required this.table, this.onTap});

  final TableView table;
  final VoidCallback? onTap;

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length.clamp(0, 2)).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String _since(DateTime? at) {
    if (at == null) return '';
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 60) return '${m < 0 ? 0 : m}m';
    return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final order = table.order;
    final billed = table.status == 'BILL_PRINTED';
    final busy = order != null || table.status == 'OCCUPIED' || billed;
    final reserved = table.status == 'RESERVED';
    final border = billed
        ? t.color.background.warning
        : busy
            ? t.color.border.accent
            : context.pos.cardBorder;
    final fill = billed
        ? ext.warningSubtle
        : busy
            ? ext.accentSubtle
            : context.pos.card;
    final small = TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size);
    final waiter = order?.waiterName;

    Widget line(IconData icon, String text, Color colour) => Row(
          children: [
            Icon(icon, size: t.typography.body.size, color: colour),
            SizedBox(width: t.spacing.xs),
            Flexible(child: Text(text, style: TextStyle(color: colour, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
          ],
        );

    return Semantics(
      button: true,
      label: '${table.name}, ${table.seats} seats, ${tableStatusLabel(table.status)}',
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radius.lg),
          side: BorderSide(color: border, width: busy ? t.borderWidth.thick : t.borderWidth.hairline),
        ),
        child: InkWell(
          key: ValueKey('pos-table-${table.id}'),
          borderRadius: BorderRadius.circular(t.radius.lg),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(t.spacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(table.name,
                          style: TextStyle(fontSize: t.typography.title.size, fontWeight: FontWeight.w700, color: t.color.content.primary),
                          overflow: TextOverflow.ellipsis),
                    ),
                    SizedBox(width: t.spacing.xs),
                    Text('${table.seats}p', style: small),
                    const Spacer(),
                    if (waiter != null && waiter.isNotEmpty)
                      Text(_initials(waiter), style: small.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                if (busy) ...[
                  if (order?.openedAt != null)
                    line(Icons.schedule, _since(order!.openedAt), billed ? context.ext.onWarningSubtle : t.color.border.accent),
                  if (order != null)
                    Text(formatWire(order.grandTotal),
                        key: ValueKey('pos-table-spend-${table.id}'),
                        style: TextStyle(fontWeight: FontWeight.w700, color: t.color.content.primary)),
                  if (billed) Text('Bill printed', style: small),
                ] else if (reserved)
                  line(Icons.event_outlined, 'Reserved', t.color.content.secondary)
                else
                  line(Icons.check_circle_outline, 'Free', t.color.background.success),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<int?> _askCovers(BuildContext context, TableView table) {
  return showDialog<int>(
    context: context,
    builder: (dialogContext) {
      final seats = table.seats < 1 ? 1 : table.seats;
      return PosDialogFrame(
        title: 'How many guests at ${table.name}?',
        subtitle: 'The table seats $seats.',
        width: 420,
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var n = 1; n <= seats; n++)
              PosChoiceChip(
                label: '$n',
                selected: false,
                minHeight: 52,
                onTap: () => Navigator.of(dialogContext).pop(n),
              ),
          ],
        ),
      );
    },
  );
}

// --- offline sync --------------------------------------------------------------

/// Banner for queued orders: "Offline — 2 orders will sync".
class _SyncBanner extends ConsumerWidget {
  const _SyncBanner({required this.offline});

  final bool offline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(offlinePendingCountProvider).valueOrNull ?? 0;
    if (count == 0 && !offline) return const SizedBox.shrink();
    final noun = count == 1 ? 'order' : 'orders';
    final message = offline
        ? 'Offline — $count $noun will sync'
        : '$count $noun waiting to sync';
    return Padding(
      padding: EdgeInsets.only(bottom: context.tokens.spacing.sm),
      child: AppBanner(message: message, tone: StatusTone.warning),
    );
  }
}

/// Shown at `/pos/offline-<id>` until the queued order reaches the server.
class _OfflinePending extends ConsumerStatefulWidget {
  const _OfflinePending({required this.offlineId});

  final String offlineId;

  @override
  ConsumerState<_OfflinePending> createState() => _OfflinePendingState();
}

class _OfflinePendingState extends ConsumerState<_OfflinePending> {
  OfflineOrderQueue? _queue;
  StreamSubscription<(String, OrderView)>? _sub;
  OfflineQueueEntry? _entry;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final queue = await ref.read(offlineOrderQueueProvider.future);
    if (!mounted) return;
    _queue = queue;
    _sub = queue.synced.listen((event) {
      if (event.$1 == widget.offlineId && mounted) {
        context.go('/pos/${event.$2.id}');
      }
    });
    _refresh();
  }

  void _refresh() {
    final queue = _queue;
    if (queue == null) return;
    OfflineQueueEntry? found;
    for (final e in queue.entries) {
      if (e.offlineId == widget.offlineId) found = e;
    }
    setState(() => _entry = found);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _retry() async {
    final queue = _queue;
    if (queue == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await queue.flush();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result.stillPending > 0
          ? 'Still offline. It will sync when the connection is back.'
          : null;
    });
    _refresh();
  }

  Future<void> _discard() async {
    final queue = _queue;
    if (queue == null) return;
    await queue.discard(widget.offlineId);
    if (mounted) context.go('/pos');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final entry = _entry;
    final request = entry?.request;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.spacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: t.color.content.secondary),
              SizedBox(height: t.spacing.md),
              Text(
                entry == null ? 'Not in the sync queue any more' : 'This order is waiting to sync',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              SizedBox(height: t.spacing.sm),
              if (request != null)
                Text(
                  [
                    OrderTypes.label(request.type),
                    if (request.covers != null) '${request.covers} guests',
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.color.content.secondary),
                )
              else
                Text(
                  'It may have synced already. Check Orders for it.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.color.content.secondary),
                ),
              if (entry != null && entry.isRejected) ...[
                SizedBox(height: t.spacing.md),
                InlineAlert(message: 'The server did not accept this order: ${entry.lastError}'),
              ],
              if (_message != null) ...[
                SizedBox(height: t.spacing.md),
                InlineAlert(message: _message!, tone: StatusTone.warning),
              ],
              SizedBox(height: t.spacing.lg),
              if (entry != null)
                AppButton(
                  label: 'Try again now',
                  variant: AppButtonVariant.primary,
                  loading: _busy,
                  onPressed: _busy ? null : _retry,
                ),
              if (entry != null && entry.isRejected) ...[
                SizedBox(height: t.spacing.sm),
                AppButton(
                  label: 'Discard this order',
                  variant: AppButtonVariant.danger,
                  onPressed: _busy ? null : _discard,
                ),
              ],
              SizedBox(height: t.spacing.sm),
              AppButton(
                label: 'Back to tables',
                variant: AppButtonVariant.ghost,
                onPressed: () => context.go('/pos'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- order workspace ---------------------------------------------------------

class _OrderWorkspace extends ConsumerStatefulWidget {
  const _OrderWorkspace({required this.orderId});

  final String orderId;

  @override
  ConsumerState<_OrderWorkspace> createState() => _OrderWorkspaceState();
}

class _OrderWorkspaceState extends ConsumerState<_OrderWorkspace> {
  /// null = Favourites. [_combosKey] = combos.
  String? _category;
  String _search = '';

  /// The qty row next to search: the next product tap adds this many, then it
  /// goes back to 1 (handoff: "repeat order of 3 × Kingfisher = 2 taps").
  int _qty = 1;

  PosOrderController get _ctrl => ref.read(posOrderProvider(widget.orderId).notifier);

  OrderView? get _order => ref.read(posOrderProvider(widget.orderId)).order;

  /// Adds [product]. Sizes without modifiers open the variant sheet; modifier
  /// groups open the modifier sheet; anything else is added straight away with
  /// the qty row's quantity.
  Future<void> _tapProduct(PosMenu menu, PosProduct product) async {
    final order = _order;
    if (order == null) return;
    final quantity = _qty;
    final usage = ref.read(productUsageProvider).valueOrNull;
    usage?.record(product.id);
    setState(() => _qty = 1);

    final groups = menu.groupsFor(product);
    if (groups.isNotEmpty) {
      final sel = await showModifierSheet(
        context,
        product: product,
        variant: product.defaultVariant,
        groups: groups,
        covers: order.covers,
        initialQuantity: quantity,
      );
      if (sel == null || !mounted) return;
      await _ctrl.addLine(
        AddItem(
          productId: product.id,
          variantId: sel.variantId,
          quantity: sel.quantity,
          seat: sel.seat,
          note: sel.note,
          modifierOptionIds: sel.optionIds,
        ),
        name: product.name,
        seat: sel.seat,
      );
      return;
    }
    if (product.variants.length > 1) {
      final sel = await showVariantSheet(context, product: product, covers: order.covers, quantity: quantity);
      if (sel == null || !mounted) return;
      await _ctrl.addLine(
        AddItem(productId: product.id, variantId: sel.variant.id, quantity: sel.quantity, seat: sel.seat),
        name: '${product.name} ${sel.variant.name}',
        seat: sel.seat,
      );
      return;
    }
    await _ctrl.addLine(
      AddItem(productId: product.id, variantId: product.defaultVariant?.id, quantity: quantity),
      name: product.name,
    );
  }

  Future<void> _tapCombo(PosCombo combo) =>
      _ctrl.addLine(AddItem(comboId: combo.id), name: combo.name);

  Future<void> _send() async {
    final result = await _ctrl.send();
    if (result == null || !mounted) return;
    final sent = result.tickets.map((t) => '${t.kind} ${t.station} #${t.seq}').join(', ');
    showAppToast(context, result.tickets.isEmpty ? 'Nothing new to send.' : 'Sent: $sent');
  }

  Future<void> _hold() async {
    final order = _order;
    if (order == null) return;
    await _ctrl.setHold(held: !order.isHeld);
  }

  Future<void> _discount() async {
    final order = _order;
    if (order == null) return;
    final updated = await showDiscountDialog(context, order: order);
    if (updated == null || !mounted) return;
    _ctrl.replaceOrder(updated);
    showAppToast(context, 'Discount applied.');
  }

  Future<void> _void() async {
    final order = _order;
    if (order == null) return;
    final updated = await showVoidDialog(context, order: order);
    if (updated == null || !mounted) return;
    _ctrl.replaceOrder(updated);
  }

  Future<void> _transfer() async {
    final order = _order;
    if (order == null) return;
    final updated = await showTransferDialog(context, order: order);
    if (updated == null || !mounted) return;
    _ctrl.replaceOrder(updated);
    showAppToast(context, 'Order updated.');
  }

  Future<void> _bill() async {
    final updated = await _ctrl.printBill();
    if (updated == null || !mounted) return;
    showAppToast(context, 'Bill sent to the receipt printer.');
  }

  Future<void> _closeTable() async {
    final updated = await _ctrl.closeTable();
    if (updated == null || !mounted) return;
    showAppToast(context, 'Table closed.');
    context.go('/pos');
  }

  PosTicketActions get _actions => PosTicketActions(
        onLine: (item) => showLinePanel(
          context,
          orderId: widget.orderId,
          itemId: item.id,
          onDiscount: _discount,
          onVoid: _void,
        ),
        onSend: _send,
        onHold: _hold,
        onSplit: () => context.go('/pos/${widget.orderId}/pay'),
        onDiscount: _discount,
        onTransfer: _transfer,
        onVoid: _void,
        onPrintBill: _bill,
        onPay: () => context.go('/pos/${widget.orderId}/pay'),
        onCloseTable: _closeTable,
      );

  void _openTicketSheet() {
    final height = MediaQuery.of(context).size.height * 0.88;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SizedBox(
        height: height,
        child: PosTicketPanel(orderId: widget.orderId, actions: _actions),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(posOrderProvider(widget.orderId));
    final order = state.order;
    if (order == null) {
      if (state.error != null && !state.loading) {
        return Padding(
          padding: EdgeInsets.all(context.tokens.spacing.md),
          child: ErrorState(
            message: state.error!,
            onRetry: () => _ctrl.load(),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    final menu = ref.watch(posMenuProvider).valueOrNull ?? const PosMenu();
    final menuError = ref.watch(posMenuProvider).error;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= wideLayoutMinWidth;
        final main = _WorkspaceMain(
          order: order,
          menu: menu,
          menuError: menuError == null ? null : ApiError.from(menuError).message,
          state: state,
          wide: wide,
          category: _category,
          search: _search,
          onCategory: (c) => setState(() => _category = c),
          onSearch: (s) => setState(() => _search = s),
          qty: _qty,
          onQty: (q) => setState(() => _qty = q),
          onProduct: (p) => _tapProduct(menu, p),
          onCombo: _tapCombo,
          actions: _actions,
          onBack: () => context.go('/pos'),
          onDismissError: _ctrl.clearError,
          onOpenTicket: _openTicketSheet,
        );
        if (!wide) return main;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: main),
            Container(
              width: PosTokens.sidePanelWidth,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: context.pos.cardBorder, width: context.tokens.borderWidth.hairline)),
              ),
              child: PosTicketPanel(orderId: widget.orderId, actions: _actions),
            ),
          ],
        );
      },
    );
  }
}

class _WorkspaceMain extends ConsumerWidget {
  const _WorkspaceMain({
    required this.order,
    required this.menu,
    required this.menuError,
    required this.state,
    required this.wide,
    required this.category,
    required this.search,
    required this.onCategory,
    required this.onSearch,
    required this.qty,
    required this.onQty,
    required this.onProduct,
    required this.onCombo,
    required this.actions,
    required this.onBack,
    required this.onDismissError,
    required this.onOpenTicket,
  });

  final OrderView order;
  final PosMenu menu;
  final String? menuError;
  final PosOrderState state;
  final bool wide;
  final String? category;
  final String search;
  final ValueChanged<String?> onCategory;
  final ValueChanged<String> onSearch;
  final int qty;
  final ValueChanged<int> onQty;
  final ValueChanged<PosProduct> onProduct;
  final ValueChanged<PosCombo> onCombo;
  final PosTicketActions actions;
  final VoidCallback onBack;
  final VoidCallback onDismissError;
  final VoidCallback onOpenTicket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final usage = ref.watch(productUsageProvider).valueOrNull;
    final favourites = usage?.topIds() ?? const <String>[];
    final products = _productsFor(menu, favourites, search);
    final combos = [
      for (final c in menu.combos)
        if (search.isEmpty || c.name.toLowerCase().contains(search.toLowerCase())) c,
    ];
    final showCombos = category == _combosKey && search.isEmpty;
    final lineCount = order.liveItems.length + state.pending.length;
    final categoryColors = <String, Color>{
      for (final c in menu.categories)
        if (parseHexColor(c.color) != null) c.id: parseHexColor(c.color)!,
    };

    final grid = PosProductGrid(
      products: products,
      combos: combos,
      showCombos: showCombos,
      categoryColors: categoryColors,
      onProduct: onProduct,
      onCombo: onCombo,
    );
    final area = _ProductArea(search: search, onSearch: onSearch, qty: qty, onQty: onQty, grid: grid);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopBar(order: order, menu: menu, onBack: onBack),
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, 0),
          child: Column(
            children: [
              const _SyncBanner(offline: false),
              if (state.offline)
                const _SyncBanner(offline: true),
              if (state.error != null)
                AppBanner(
                  message: state.error!,
                  tone: StatusTone.danger,
                  actionLabel: 'Dismiss',
                  onAction: onDismissError,
                ),
              if (menuError != null)
                AppBanner(message: 'Menu did not load: $menuError', tone: StatusTone.danger),
            ],
          ),
        ),
        Expanded(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: PosTokens.railWidth,
                      child: _CategoryRail(
                        menu: menu,
                        selected: category,
                        hasCombos: menu.combos.isNotEmpty,
                        onSelect: onCategory,
                      ),
                    ),
                    Expanded(child: area),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Phone: one scrolling row of categories that never wraps.
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                      child: AppSegmentedBar(
                        key: const ValueKey('pos-category-bar'),
                        maxWidth: double.infinity,
                        segments: [
                          AppSegment(
                            label: 'Favourites',
                            selected: category == null,
                            onTap: () => onCategory(null),
                          ),
                          for (final c in menu.categories)
                            AppSegment(
                              key: ValueKey('pos-category-${c.id}'),
                              label: c.name,
                              selected: category == c.id,
                              onTap: () => onCategory(c.id),
                            ),
                          if (menu.combos.isNotEmpty)
                            AppSegment(
                              label: 'Combos',
                              selected: category == _combosKey,
                              onTap: () => onCategory(_combosKey),
                            ),
                        ],
                      ),
                    ),
                    Expanded(child: area),
                  ],
                ),
        ),
        if (!wide) _PhoneActionBar(order: order, state: state, lineCount: lineCount, actions: actions, onOpenTicket: onOpenTicket),
      ],
    );
  }

  /// Favourites (top used, or the first 12 when nothing has been tapped yet),
  /// one category, or a search across all products.
  List<PosProduct> _productsFor(PosMenu menu, List<String> favourites, String search) {
    if (search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      return [for (final p in menu.products) if (p.name.toLowerCase().contains(q)) p];
    }
    if (category == _combosKey) return const [];
    if (category == null) {
      final fav = [
        for (final id in favourites)
          if (menu.productById(id) != null) menu.productById(id)!,
      ];
      if (fav.isNotEmpty) return fav;
      return menu.products.take(ProductUsage.favouriteCount).toList();
    }
    return [for (final p in menu.products) if (p.categoryId == category) p];
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.order, required this.menu, required this.onBack});

  final OrderView order;
  final PosMenu menu;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final happy = menu.activeHappyHours;
    final endsAt = happy.isEmpty ? null : happy.first.endsAt;
    // One line of context: the ticket header carries guests, time and waiter.
    final place = order.table == null
        ? OrderTypes.label(order.type)
        : '${OrderTypes.label(order.type)} · Table ${order.table!.name}';
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.sm, t.spacing.sm, t.spacing.md, t.spacing.xs),
      child: Row(
        children: [
          AppIconButton(icon: Icons.arrow_back, tooltip: 'Back to tables', onPressed: onBack),
          SizedBox(width: t.spacing.xs),
          Expanded(
            child: Text(place, style: Theme.of(context).textTheme.titleLarge, overflow: TextOverflow.ellipsis),
          ),
          if (happy.isNotEmpty)
            BrassBadge(
              label: endsAt == null
                  ? 'Happy hour on'
                  : 'Happy hour ends ${formatClock(endsAt.toLocal())}',
            ),
        ],
      ),
    );
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.menu,
    required this.selected,
    required this.hasCombos,
    required this.onSelect,
  });

  final PosMenu menu;
  final String? selected;
  final bool hasCombos;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: EdgeInsets.all(t.spacing.sm),
      children: [
        _RailItem(label: 'Favourites', selected: selected == null, onTap: () => onSelect(null)),
        for (final c in menu.categories)
          _RailItem(
            key: ValueKey('pos-category-${c.id}'),
            label: c.name,
            color: parseHexColor(c.color),
            selected: selected == c.id,
            onTap: () => onSelect(c.id),
          ),
        if (hasCombos)
          _RailItem(
            label: 'Combos & buckets',
            selected: selected == _combosKey,
            onTap: () => onSelect(_combosKey),
          ),
      ],
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final dot = color;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Material(
        color: selected ? pos.card : Colors.transparent,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(t.radius.md),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: context.ext.controlMd),
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                if (dot != null) ...[
                  Container(
                    width: t.spacing.sm,
                    height: t.spacing.sm,
                    decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                  SizedBox(width: t.spacing.sm),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: selected ? text.labelLarge : text.labelMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Search, then the qty row (1, 2, 3, 5), then the tiles.
class _ProductArea extends StatelessWidget {
  const _ProductArea({
    required this.search,
    required this.onSearch,
    required this.qty,
    required this.onQty,
    required this.grid,
  });

  final String search;
  final ValueChanged<String> onSearch;
  final int qty;
  final ValueChanged<int> onQty;
  final Widget grid;

  static const _quantities = [1, 2, 3, 5];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final qtyBar = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Qty', style: text.labelMedium),
        SizedBox(width: t.spacing.sm),
        SizedBox(
          width: PosTokens.tillTarget * _quantities.length,
          child: AppSegmentedBar(
            key: const ValueKey('pos-qty-bar'),
            minSegmentWidth: PosTokens.tillTarget,
            segments: [
              for (final q in _quantities)
                AppSegment(
                  key: ValueKey('pos-qty-$q'),
                  label: '$q',
                  selected: qty == q,
                  onTap: () => onQty(q),
                ),
            ],
          ),
        ),
      ],
    );
    final field = AppTextField(
      label: 'Search menu',
      hint: 'Type a product name',
      prefix: const Icon(Icons.search),
      onChanged: onSearch,
    );
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Side by side when there is room, stacked on a phone.
              if (constraints.maxWidth >= PosTokens.tillTarget * 10) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [Expanded(child: field), SizedBox(width: t.spacing.md), qtyBar],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [field, SizedBox(height: t.spacing.sm), qtyBar],
              );
            },
          ),
        ),
        Expanded(child: grid),
      ],
    );
  }
}

/// Phone bottom bar: the order (opens the ticket), Send and Pay, in thumb reach.
class _PhoneActionBar extends ConsumerWidget {
  const _PhoneActionBar({
    required this.order,
    required this.state,
    required this.lineCount,
    required this.actions,
    required this.onOpenTicket,
  });

  final OrderView order;
  final PosOrderState state;
  final int lineCount;
  final PosTicketActions actions;
  final VoidCallback onOpenTicket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final canEdit = can(ref, Perm.salesOrdersTake, AccessLevel.edit) && order.isOpen && !order.isPaid;
    final canPay = can(ref, Perm.salesPaymentsTake, AccessLevel.edit) && order.isOpen && order.liveItems.isNotEmpty;
    final unsent = order.newItems.length;
    final payable = order.totals.paidValue > 0 ? order.totals.dueValue : order.totals.grandTotalValue;
    return Container(
      color: context.pos.card,
      padding: EdgeInsets.all(t.spacing.sm),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                key: const ValueKey('pos-view-order'),
                label: lineCount == 0 ? 'Order' : 'Order ($lineCount)',
                onPressed: onOpenTicket,
              ),
            ),
            if (canEdit) ...[
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: AppButton(
                  key: const ValueKey('pos-phone-send'),
                  label: unsent > 0 ? 'Send ($unsent)' : 'Send',
                  variant: AppButtonVariant.soft,
                  loading: state.busy,
                  onPressed: (unsent == 0 || state.busy) ? null : actions.onSend,
                ),
              ),
            ],
            if (canPay) ...[
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: AppButton(
                  key: const ValueKey('pos-phone-pay'),
                  label: formatRupees(payable),
                  variant: AppButtonVariant.primary,
                  onPressed: (state.offline || state.busy) ? null : actions.onPay,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Icon for an order type in the order-type bar.
IconData orderTypeIcon(String type) => switch (type) {
      OrderTypes.dineIn => Icons.restaurant,
      OrderTypes.barCounter => Icons.local_bar,
      OrderTypes.takeaway => Icons.shopping_bag_outlined,
      OrderTypes.delivery => Icons.delivery_dining,
      _ => Icons.receipt_long,
    };

enum _HeaderAction { cashInOut, clock, refresh }

/// "Start an order" title with the till's side actions (cash in / out, clock
/// in / out, refresh tables). The title always stays on one line: from
/// [QuickStartTokens.inlineActionsFrom] the actions sit beside it; on narrower
/// screens they fold into one "More actions" menu.
class _QuickStartHeader extends StatelessWidget {
  const _QuickStartHeader({
    required this.canCashInOut,
    required this.onCashInOut,
    required this.onRefresh,
  });

  final bool canCashInOut;
  final VoidCallback onCashInOut;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cashLabel = context.accL10n.acc_pos_cash_in_out;
    final clockLabel = context.hrMeL10n.hr_me_clock_title;
    const refreshLabel = 'Refresh tables';
    final title = Semantics(
      header: true,
      child: Text(
        'Start an order',
        style: Theme.of(context).textTheme.headlineSmall,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= QuickStartTokens.inlineActionsFrom) {
        return Row(
          children: [
            Expanded(child: title),
            // Phase 7 (A-E): paid-in / paid-out of the cash drawer (cashier LIMITED).
            if (canCashInOut)
              AppButton(
                key: const ValueKey('pos-cash-in-out'),
                label: cashLabel,
                icon: Icons.swap_vert,
                variant: AppButtonVariant.ghost,
                onPressed: onCashInOut,
              ),
            // Phase 8 (H-E): clock in / out, for yourself or by a colleague's PIN.
            AppIconButton(
              key: const ValueKey('pos-clock'),
              icon: Icons.access_time,
              tooltip: clockLabel,
              onPressed: () => showClockDialog(context),
            ),
            AppIconButton(
              icon: Icons.refresh,
              tooltip: refreshLabel,
              onPressed: onRefresh,
            ),
          ],
        );
      }
      final items = <(_HeaderAction, IconData, String, Key)>[
        if (canCashInOut) (_HeaderAction.cashInOut, Icons.swap_vert, cashLabel, const ValueKey('pos-cash-in-out')),
        (_HeaderAction.clock, Icons.access_time, clockLabel, const ValueKey('pos-clock')),
        (_HeaderAction.refresh, Icons.refresh, refreshLabel, const ValueKey('pos-refresh')),
      ];
      return Row(
        children: [
          Expanded(child: title),
          PopupMenuButton<_HeaderAction>(
            key: const ValueKey('pos-header-more'),
            tooltip: 'More actions',
            icon: const Icon(Icons.more_vert),
            style: IconButton.styleFrom(minimumSize: const Size.square(PosTokens.tillTarget)),
            onSelected: (a) {
              switch (a) {
                case _HeaderAction.cashInOut:
                  onCashInOut();
                case _HeaderAction.clock:
                  showClockDialog(context);
                case _HeaderAction.refresh:
                  onRefresh();
              }
            },
            itemBuilder: (_) => [
              for (final (action, icon, label, key) in items)
                PopupMenuItem<_HeaderAction>(
                  key: key,
                  value: action,
                  height: PosTokens.tillTarget,
                  child: Row(
                    children: [
                      Icon(icon, size: t.typography.title.size),
                      SizedBox(width: t.spacing.sm),
                      Text(label),
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
    });
  }
}
