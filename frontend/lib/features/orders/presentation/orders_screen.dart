import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../online/presentation/order_channel_badge.dart';
import '../../pos/presentation/dialogs/manager_pin_dialog.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/orders_repository.dart';

final _clock = DateFormat('h:mm a');

const _typeItems = [
  AppSelectItem('', 'All types'),
  AppSelectItem('DINE_IN', 'Dine-in'),
  AppSelectItem('BAR_COUNTER', 'Bar counter'),
  AppSelectItem('TAKEAWAY', 'Takeaway'),
  AppSelectItem('DELIVERY', 'Delivery'),
];

const _paymentItems = [
  AppSelectItem('', 'All payments'),
  AppSelectItem('CASH', 'Cash'),
  AppSelectItem('UPI', 'UPI'),
  AppSelectItem('CARD', 'Card'),
];

/// Date presets, newest first: (label, days, days ago the range ends).
const _datePresets = [
  ('Today', 1, 0),
  ('Yesterday', 1, 1),
  ('This week', 7, 0),
  ('30 days', 30, 0),
];

/// Status chips. Counted on the device from the day's list.
enum _StatusChip { all, open, unpaid, paid, refunds, online }

String _chipLabel(_StatusChip c) => switch (c) {
      _StatusChip.all => 'All',
      _StatusChip.open => 'Open',
      _StatusChip.unpaid => 'Unpaid',
      _StatusChip.paid => 'Paid',
      _StatusChip.refunds => 'Refunds',
      _StatusChip.online => 'Online',
    };

bool _chipMatches(_StatusChip c, OrderRow r) => switch (c) {
      _StatusChip.all => true,
      _StatusChip.open => r.status == 'OPEN' || r.status == 'SENT',
      _StatusChip.unpaid => r.status == 'BILLED',
      _StatusChip.paid => r.status == 'PAID' || r.status == 'CLOSED',
      _StatusChip.refunds => r.status == 'REFUNDED',
      _StatusChip.online => r.source == 'AGGREGATOR' || r.source == 'ONLINE',
    };

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  _StatusChip _chip = _StatusChip.all;
  String _type = '';
  String _payment = '';
  int _preset = 0;
  String _search = '';
  String? _drawerOrderId;

  OrderQuery get _query => (
        status: null,
        type: _type.isEmpty ? null : _type,
        payment: _payment.isEmpty ? null : _payment,
        search: _search,
        days: _datePresets[_preset].$2,
        endDaysAgo: _datePresets[_preset].$3,
      );

  /// Wide screens show the order beside the list; phones open the drawer.
  void _open(OrderRow row, {required bool side}) {
    setState(() => _drawerOrderId = row.id);
    if (!side) _scaffoldKey.currentState?.openEndDrawer();
  }

  /// True when anything differs from the default view: today, all orders.
  bool get _filtersOn => _preset != 0 || _chip != _StatusChip.all || _type.isNotEmpty || _payment.isNotEmpty;

  void _resetFilters() {
    _preset = 0;
    _chip = _StatusChip.all;
    _type = '';
    _payment = '';
  }

  /// Period, status, type and payment live in one sheet behind the Filters
  /// button, so the list starts right under search.
  Future<void> _filters() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
          builder: (context, setSheet) => Consumer(builder: (context, ref, _) {
                final t = context.tokens;
                final filtersOn = _filtersOn;
                final async = ref.watch(ordersSearchProvider(_query));
                String statusLabel(_StatusChip c) => _statusLabel(c, async);
                return SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(t.spacing.lg, 0, t.spacing.lg, t.spacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Filters', style: Theme.of(context).textTheme.titleMedium),
                        SizedBox(height: t.spacing.md),
                        AppSelect<int>(
                          key: const ValueKey('orders-date'),
                          label: 'Period',
                          value: _preset,
                          items: [for (var i = 0; i < _datePresets.length; i++) AppSelectItem(i, _datePresets[i].$1)],
                          onChanged: (v) {
                            setState(() => _preset = v ?? 0);
                            setSheet(() {});
                          },
                        ),
                        SizedBox(height: t.spacing.md),
                        AppSelect<_StatusChip>(
                          key: const ValueKey('orders-status'),
                          label: 'Status',
                          value: _chip,
                          items: [for (final c in _StatusChip.values) AppSelectItem(c, statusLabel(c))],
                          onChanged: (v) {
                            setState(() => _chip = v ?? _StatusChip.all);
                            setSheet(() {});
                          },
                        ),
                        SizedBox(height: t.spacing.md),
                        AppSelect<String>(
                          key: const ValueKey('orders-type'),
                          label: 'Type',
                          value: _type,
                          items: _typeItems,
                          onChanged: (v) {
                            setState(() => _type = v ?? '');
                            setSheet(() {});
                          },
                        ),
                        SizedBox(height: t.spacing.md),
                        AppSelect<String>(
                          key: const ValueKey('orders-payment'),
                          label: 'Payment',
                          value: _payment,
                          items: _paymentItems,
                          onChanged: (v) {
                            setState(() => _payment = v ?? '');
                            setSheet(() {});
                          },
                        ),
                        SizedBox(height: t.spacing.lg),
                        if (filtersOn) ...[
                          AppButton(
                            key: const ValueKey('orders-filters-reset'),
                            label: 'Reset to today, all orders',
                            variant: AppButtonVariant.ghost,
                            onPressed: () {
                              setState(_resetFilters);
                              setSheet(() {});
                            },
                          ),
                          SizedBox(height: t.spacing.sm),
                        ],
                        AppButton(
                            label: 'Done',
                            variant: AppButtonVariant.primary,
                            onPressed: () => Navigator.of(context).pop()),
                      ],
                    ),
                  ),
                );
              })),
    );
  }

  /// Status name with its on-device count once the period's list is in.
  static String _statusLabel(_StatusChip c, AsyncValue<List<OrderRow>> async) {
    final all = async.valueOrNull;
    return all == null ? _chipLabel(c) : '${_chipLabel(c)} ${all.where((r) => _chipMatches(c, r)).length}';
  }

  /// What the Filters sheet narrows to, shown under search when it is not
  /// the default view, so a hidden filter never looks like missing orders.
  String _summary() => [
        _datePresets[_preset].$1,
        if (_chip != _StatusChip.all) _chipLabel(_chip),
        if (_type.isNotEmpty) _typeItems.firstWhere((i) => i.value == _type).label,
        if (_payment.isNotEmpty) _paymentItems.firstWhere((i) => i.value == _payment).label,
      ].join(' · ');

  void _refresh() {
    ref.invalidate(ordersSearchProvider(_query));
    if (_drawerOrderId != null) ref.invalidate(orderDetailProvider(_drawerOrderId!));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final async = ref.watch(ordersSearchProvider(_query));
    final all = async.valueOrNull ?? const <OrderRow>[];
    final rows = [
      for (final r in all)
        if (_chipMatches(_chip, r)) r
    ];
    final width = MediaQuery.sizeOf(context).width;
    final side = width >= OrderTokens.sideDetailFrom;
    final cards = width < OrderTokens.cardsBelow;
    final filtersOn = _filtersOn;

    String orderTitle(OrderRow r) {
      final invoiceBy =
          onlInvoiceBy(context, source: r.source, orderNumber: r.orderNumber, invoiceNumber: r.invoiceNumber);
      return invoiceBy != null ? '${r.orderNumber} · $invoiceBy' : r.orderNumber;
    }

    String where(OrderRow r) => [
          if (r.tableName != null) r.tableName!,
          _typeLabel(r.type),
        ].join(' · ');

    String time(OrderRow r) => r.paidAt == null ? '' : _clock.format(r.paidAt!.toLocal());

    final columns = <AppColumn<OrderRow>>[
      AppColumn<OrderRow>(
        label: 'Order',
        cell: (r) => Row(
          children: [
            Flexible(
                child: Text(orderTitle(r),
                    overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
            if (r.source == 'AGGREGATOR' || r.source == 'ONLINE') ...[
              SizedBox(width: t.spacing.sm),
              OrderChannelBadge(source: r.source, orderNumber: r.orderNumber),
            ],
          ],
        ),
      ),
      AppColumn<OrderRow>(label: 'Where', cell: (r) => Text(where(r), overflow: TextOverflow.ellipsis)),
      AppColumn<OrderRow>(
          label: 'Total', numeric: true, width: 100, cell: (r) => Text(formatRupees(num.tryParse(r.grandTotal) ?? 0))),
      AppColumn<OrderRow>(label: 'Status', width: 120, cell: (r) => _statusBadge(r.status)),
      AppColumn<OrderRow>(label: 'Time', width: 90, numeric: true, cell: (r) => Text(time(r))),
    ];

    final searchRow = Row(
      children: [
        Expanded(
          child: AppTextField(
            key: const ValueKey('orders-search'),
            label: 'Search',
            hint: 'Order or invoice number',
            prefix: const Icon(Icons.search),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        SizedBox(width: t.spacing.sm),
        AppButton(
          key: const ValueKey('orders-filters'),
          label: filtersOn ? 'Filters on' : 'Filters',
          icon: Icons.tune,
          variant: filtersOn ? AppButtonVariant.soft : AppButtonVariant.secondary,
          onPressed: _filters,
        ),
      ],
    );

    Widget list;
    if (async.hasError && !async.hasValue) {
      list = ErrorState(message: ApiError.from(async.error!).message, onRetry: _refresh);
    } else if (async.isLoading && !async.hasValue) {
      list = const DelayedSkeleton(child: SkeletonList());
    } else if (rows.isEmpty) {
      list = const EmptyState(
        title: 'No orders match',
        message: 'Try another day or filter.',
        icon: Icons.receipt_long_outlined,
      );
    } else if (cards) {
      list = ListView.separated(
        itemCount: rows.length,
        separatorBuilder: (_, __) => SizedBox(height: t.spacing.sm),
        itemBuilder: (context, i) {
          final r = rows[i];
          return Material(
            color: context.pos.card,
            borderRadius: BorderRadius.circular(t.radius.lg),
            child: InkWell(
              key: ValueKey('order-card-${r.id}'),
              borderRadius: BorderRadius.circular(t.radius.lg),
              onTap: () => _open(r, side: false),
              child: Padding(
                padding: EdgeInsets.all(t.spacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${orderTitle(r)} · ${where(r)}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          if (time(r).isNotEmpty)
                            Text(time(r),
                                style:
                                    TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatRupees(num.tryParse(r.grandTotal) ?? 0),
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        SizedBox(height: t.spacing.xs),
                        _statusBadge(r.status),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } else {
      list = AppDataTable<OrderRow>(
        columns: columns,
        rows: rows,
        onRowTap: (r) => _open(r, side: side),
      );
    }

    final detail = side && _drawerOrderId != null
        ? Container(
            key: const ValueKey('orders-side-detail'),
            width: OrderTokens.sideDetailWidth,
            margin: EdgeInsets.only(left: t.spacing.md),
            decoration: BoxDecoration(
              color: context.pos.card,
              borderRadius: BorderRadius.circular(t.radius.lg),
              border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: _OrderDrawer(key: ValueKey(_drawerOrderId), orderId: _drawerOrderId!, onChanged: _refresh),
          )
        : null;

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: side
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(boxShadow: context.ext.raisedShadow),
              child: Drawer(
                width: OrderTokens.sideDetailWidth,
                elevation: 0,
                child: SafeArea(
                  child: _drawerOrderId == null
                      ? const SizedBox.shrink()
                      : _OrderDrawer(key: ValueKey(_drawerOrderId), orderId: _drawerOrderId!, onChanged: _refresh),
                ),
              ),
            ),
      body: Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            searchRow,
            if (filtersOn) ...[
              SizedBox(height: t.spacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing ${_summary()} · ${rows.length}',
                      key: const ValueKey('orders-filter-summary'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                    ),
                  ),
                  AppButton(
                    key: const ValueKey('orders-filter-clear'),
                    label: 'Clear',
                    variant: AppButtonVariant.ghost,
                    onPressed: () => setState(_resetFilters),
                  ),
                ],
              ),
            ],
            SizedBox(height: t.spacing.md),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: RefreshIndicator(onRefresh: () async => _refresh(), child: list)),
                  if (detail != null) detail,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _typeLabel(String type) => switch (type) {
      'DINE_IN' => 'Dine-in',
      'BAR_COUNTER' => 'Bar counter',
      'TAKEAWAY' => 'Takeaway',
      'DELIVERY' => 'Delivery',
      _ => type,
    };

Widget _statusBadge(String status) {
  final (label, tone) = switch (status) {
    'PAID' || 'CLOSED' => ('Paid', StatusTone.success),
    'VOID' => ('Voided', StatusTone.danger),
    'REFUNDED' => ('Refunded', StatusTone.warning),
    'BILLED' => ('Bill printed', StatusTone.warning),
    'OPEN' || 'SENT' => ('Open', StatusTone.info),
    _ => (status, StatusTone.neutral),
  };
  return StatusBadge(label: label, tone: tone);
}

/// Result of the refund or void dialog.
typedef _ActionInput = ({String? amount, String reason});

/// Detail drawer for one order: lines, payments and the three actions.
class _OrderDrawer extends ConsumerStatefulWidget {
  const _OrderDrawer({super.key, required this.orderId, required this.onChanged});

  final String orderId;
  final VoidCallback onChanged;

  @override
  ConsumerState<_OrderDrawer> createState() => _OrderDrawerState();
}

class _OrderDrawerState extends ConsumerState<_OrderDrawer> {
  String? _error;
  bool _busy = false;

  /// Runs [action]. On APPROVAL_REQUIRED, asks a manager for a PIN and retries
  /// once with the approval id. Returns true when the action went through.
  Future<bool> _guarded({
    required String approvalType,
    required Map<String, dynamic> payload,
    required String reason,
    required Future<void> Function(String? approvalId) action,
  }) async {
    try {
      await action(null);
      return true;
    } catch (e) {
      final err = ApiError.from(e);
      if (err.code != 'APPROVAL_REQUIRED') {
        _fail(err.message);
        return false;
      }
    }
    if (!mounted) return false;
    final approval = await showManagerPinDialog(
      context,
      type: approvalType,
      orderId: widget.orderId,
      payload: payload,
      reason: reason,
    );
    if (approval == null) return false;
    try {
      await action(approval.id);
      return true;
    } catch (e) {
      _fail(ApiError.from(e).message);
      return false;
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _run(Future<bool> Function() work, String success) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await work();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onChanged();
      showAppToast(context, success);
    }
  }

  Future<void> _reprint() => _run(() async {
        try {
          await ref.read(ordersRepositoryProvider).reprintBill(widget.orderId);
          return true;
        } catch (e) {
          _fail(ApiError.from(e).message);
          return false;
        }
      }, 'Bill sent to the printer');

  Future<void> _refund(OrderDetail order) async {
    final input = await showDialog<_ActionInput>(
      context: context,
      builder: (_) => _ActionDialog(
        title: 'Refund ${order.orderNumber}',
        confirmLabel: 'Refund',
        withAmount: true,
        maxAmount: double.tryParse(order.paid) ?? 0,
      ),
    );
    if (input == null) return;
    final amount = input.amount ?? order.paid;
    await _run(
      () => _guarded(
        approvalType: 'REFUND',
        payload: {'amount': amount},
        reason: input.reason,
        action: (approvalId) => ref.read(ordersRepositoryProvider).refund(
              widget.orderId,
              amount: amount,
              reason: input.reason,
              approvalId: approvalId,
            ),
      ),
      'Refund recorded',
    );
  }

  Future<void> _void(OrderDetail order) async {
    final input = await showDialog<_ActionInput>(
      context: context,
      builder: (_) => _ActionDialog(
        title: 'Void ${order.orderNumber}?',
        confirmLabel: 'Void order',
        destructive: true,
      ),
    );
    if (input == null) return;
    await _run(
      () => _guarded(
        approvalType: 'VOID',
        payload: const {},
        reason: input.reason,
        action: (approvalId) => ref.read(ordersRepositoryProvider).voidOrder(
              widget.orderId,
              reason: input.reason,
              approvalId: approvalId,
            ),
      ),
      'Order voided',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final detail = ref.watch(orderDetailProvider(widget.orderId));
    final canRefund = can(ref, Perm.salesPaymentsTake, AccessLevel.edit);
    final canVoid = can(ref, Perm.salesVoid, AccessLevel.request);

    return detail.when(
      loading: () => DelayedSkeleton(child: SkeletonList()),
      error: (e, _) => ErrorState(
        message: ApiError.from(e).message,
        onRetry: () => ref.invalidate(orderDetailProvider(widget.orderId)),
      ),
      data: (order) {
        final canVoidNow = canVoid && !order.hasPayments && order.status != 'VOID';
        final canRefundNow = canRefund && order.hasPayments && order.status != 'VOID';
        return ListView(
          padding: EdgeInsets.all(t.spacing.md),
          children: [
            Text(order.orderNumber, style: Theme.of(context).textTheme.titleLarge),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.sm,
              children: [
                _statusBadge(order.status),
                if (order.tableName != null) StatusBadge(label: order.tableName!, tone: StatusTone.neutral),
                if (order.invoiceNumber != null) StatusBadge(label: order.invoiceNumber!, tone: StatusTone.neutral),
              ],
            ),
            SizedBox(height: t.spacing.md),
            if (_error != null) ...[
              InlineAlert(message: _error!),
              SizedBox(height: t.spacing.sm),
            ],
            AppCard(
              title: 'Items',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final line in order.items)
                    _Line(
                      label: '${line.quantity} × ${line.name}${line.seat == null ? '' : ' (seat ${line.seat})'}',
                      value: '₹${line.total}',
                    ),
                  if (order.items.isEmpty) const Text('No items'),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            AppCard(
              title: 'Payments',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in order.payments)
                    _Line(
                      label: '${p.method}${p.status == 'REFUNDED' ? ' (refunded)' : ''}',
                      value: '₹${p.amount}',
                    ),
                  if (order.payments.isEmpty) const Text('No payments yet'),
                  SizedBox(height: t.spacing.sm),
                  _Line(label: 'Total', value: '₹${order.grandTotal}'),
                  _Line(label: 'Paid', value: '₹${order.paid}'),
                  _Line(label: 'Due', value: '₹${order.due}'),
                ],
              ),
            ),
            SizedBox(height: t.spacing.md),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  label: 'Reprint bill',
                  icon: Icons.print_outlined,
                  onPressed: _busy ? null : _reprint,
                ),
                if (canRefundNow)
                  AppButton(
                    label: 'Refund',
                    icon: Icons.undo,
                    onPressed: _busy ? null : () => _refund(order),
                  ),
                if (canVoidNow)
                  AppButton(
                    label: 'Void order',
                    icon: Icons.block,
                    variant: AppButtonVariant.danger,
                    onPressed: _busy ? null : () => _void(order),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Reason (and optional amount) for a refund or void. Pops an [_ActionInput].
class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.title,
    required this.confirmLabel,
    this.withAmount = false,
    this.maxAmount = 0,
    this.destructive = false,
  });

  final String title;
  final String confirmLabel;
  final bool withAmount;
  final double maxAmount;
  final bool destructive;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String? _amountError;
  String? _reasonError;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    final reason = _reason.text.trim();
    String? amount;
    String? amountError;
    if (widget.withAmount) {
      final value = double.tryParse(_amount.text.trim());
      if (value == null || value <= 0 || value > widget.maxAmount) {
        amountError = 'Enter more than 0 and up to ₹${widget.maxAmount.toStringAsFixed(2)}';
      } else {
        amount = value.toStringAsFixed(2);
      }
    }
    setState(() {
      _amountError = amountError;
      _reasonError = reason.isEmpty ? 'Enter a reason' : null;
    });
    if (amountError != null || _reasonError != null) return;
    Navigator.of(context).pop<_ActionInput>((amount: amount, reason: reason));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.withAmount) ...[
              AppTextField(
                label: 'Amount',
                controller: _amount,
                keyboardType: TextInputType.number,
                errorText: _amountError,
                hint: widget.maxAmount.toStringAsFixed(2),
                helperText: 'Leave as the full paid amount for a full refund.',
              ),
              SizedBox(height: t.spacing.md),
            ],
            AppTextField(
              label: 'Reason',
              controller: _reason,
              errorText: _reasonError,
              autofocus: true,
            ),
          ],
        ),
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: widget.confirmLabel,
          variant: widget.destructive ? AppButtonVariant.danger : AppButtonVariant.primary,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
