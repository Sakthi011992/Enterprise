import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../crm/presentation/pos_customer_chip.dart';
import '../data/pos_models.dart';
import 'dialogs/dialog_frame.dart';
import 'pos_line_panel.dart';
import 'pos_format.dart';
import 'pos_order_controller.dart';

/// Callbacks from the ticket panel into the POS screen. The screen owns the
/// dialogs and the navigation.
class PosTicketActions {
  const PosTicketActions({
    required this.onLine,
    required this.onSend,
    required this.onHold,
    required this.onSplit,
    required this.onDiscount,
    required this.onTransfer,
    required this.onVoid,
    required this.onPrintBill,
    required this.onPay,
    required this.onCloseTable,
    required this.onShareBill,
  });

  /// A line was tapped: the screen opens the line panel for it.
  final void Function(OrderItemView item) onLine;
  final VoidCallback onSend;
  final VoidCallback onHold;
  final VoidCallback onSplit;
  final VoidCallback onDiscount;
  final VoidCallback onTransfer;
  final VoidCallback onVoid;
  final VoidCallback onPrintBill;
  final VoidCallback onPay;
  final VoidCallback onCloseTable;
  final VoidCallback onShareBill;
}

/// The ticket (Dec 2026 redesign, pos-order-screen HANDOFF): header with the
/// table, guests, minutes open, order number and waiter; lines grouped by seat
/// (courses are not in the data model yet); totals; and one 56 px action row:
/// Print, Send (n), Pay ₹… . Hold, Split, Discount, Transfer, Void and Close
/// table live in the ⋯ menu. It watches the order itself, so the wide side
/// panel and the phone sheet stay in step.
class PosTicketPanel extends ConsumerWidget {
  const PosTicketPanel({super.key, required this.orderId, required this.actions});

  final String orderId;
  final PosTicketActions actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final state = ref.watch(posOrderProvider(orderId));
    final order = state.order;
    final canEdit = can(ref, Perm.salesOrdersTake, AccessLevel.edit);
    final canDiscount = can(ref, Perm.salesDiscountGive, AccessLevel.request);
    final canVoid = can(ref, Perm.salesVoid, AccessLevel.request);
    final canPay = can(ref, Perm.salesPaymentsTake, AccessLevel.edit);
    final canBill = can(ref, Perm.salesPaymentsTake, AccessLevel.view);
    final canCrmView = can(ref, Perm.crmCustomers, AccessLevel.view);
    final canCrmEdit = can(ref, Perm.crmCustomers, AccessLevel.edit);

    if (order == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final lines = order.liveItems;
    final due = order.totals.dueValue;
    final payable = order.totals.paidValue > 0 ? due : order.totals.grandTotalValue;
    final unsent = order.newItems.length;
    final editable = canEdit && order.isOpen && !order.isPaid;
    final busy = state.busy;

    // The ⋯ menu: only what this role may do right now (hidden, not disabled).
    final menu = <_MenuAction>[
      if (canEdit && order.isOpen)
        _MenuAction('pos-menu-hold', order.isHeld ? 'Resume' : 'Hold', Icons.pause_circle_outline, actions.onHold),
      if (canEdit && lines.isNotEmpty && order.isOpen)
        _MenuAction('pos-menu-split', 'Split bill', Icons.call_split, actions.onSplit),
      if (canDiscount && editable)
        _MenuAction('pos-menu-discount', 'Discount', Icons.percent, actions.onDiscount),
      if (canEdit && editable)
        _MenuAction('pos-menu-transfer', 'Transfer', Icons.swap_horiz, actions.onTransfer),
      if (canVoid && editable && lines.isNotEmpty)
        _MenuAction('pos-menu-void', 'Void item', Icons.block, actions.onVoid),
      if (canEdit && order.type == OrderTypes.dineIn && order.status == OrderStatuses.paid)
        _MenuAction('pos-menu-close', 'Close table', Icons.check_circle_outline, actions.onCloseTable),
      if (canPay && order.isPaid && order.invoiceNumber != null)
        _MenuAction('pos-menu-share-bill', AppLocalizations.of(context).bill_action, Icons.send_to_mobile, actions.onShareBill),
    ];

    final showSend = canEdit && editable;
    final showPay = canPay && order.isOpen && lines.isNotEmpty;
    final showPrint = canBill && order.isOpen && lines.isNotEmpty;

    return Container(
      color: pos.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.sm, t.spacing.sm),
            child: _Header(order: order, menu: busy ? const [] : menu),
          ),
          // Phase 6 (R-D): the guest profile on the bill.
          if (order.customer != null || (editable && canCrmView))
            Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PosCustomerChip(
                  orderId: orderId,
                  customer: order.customer,
                  canChange: editable && (order.customer != null || canCrmView),
                  canCreate: canCrmEdit,
                  onOrder: (o) => ref.read(posOrderProvider(orderId).notifier).replaceOrder(o),
                ),
              ),
            ),
          Divider(height: t.borderWidth.hairline, thickness: t.borderWidth.hairline, color: pos.cardBorder),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
              children: [
                if (lines.isEmpty && state.pending.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: t.spacing.xl, horizontal: t.spacing.md),
                    child: Column(
                      children: [
                        Icon(Icons.touch_app_outlined, color: t.color.content.muted),
                        SizedBox(height: t.spacing.sm),
                        Text('Tap an item to start', textAlign: TextAlign.center, style: text.bodyMedium),
                      ],
                    ),
                  ),
                for (final p in state.pending) _PendingRow(line: p),
                for (final group in groupLinesBySeat(lines)) ...[
                  if (group.heading != null) _GroupHeading(label: group.heading!),
                  for (final item in group.items)
                    _LineRow(
                      key: ValueKey('pos-line-${item.id}'),
                      item: item,
                      held: order.isHeld,
                      onTap: () => actions.onLine(item),
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
            child: _Totals(order: order),
          ),
          if (showSend || showPay || showPrint)
            Padding(
              padding: EdgeInsets.all(t.spacing.md),
              child: Row(
                children: [
                  if (showPrint) ...[
                    _SquareAction(
                      key: const ValueKey('pos-print-bill'),
                      icon: Icons.print_outlined,
                      tooltip: 'Print bill',
                      onPressed: busy ? null : actions.onPrintBill,
                    ),
                    SizedBox(width: t.spacing.sm),
                  ],
                  if (showSend) ...[
                    Expanded(
                      child: AppButton(
                        key: const ValueKey('pos-send'),
                        label: unsent > 0 ? 'Send ($unsent)' : 'Send',
                        icon: Icons.send_outlined,
                        variant: AppButtonVariant.soft,
                        loading: busy,
                        onPressed: (unsent == 0 || busy) ? null : actions.onSend,
                      ),
                    ),
                    if (showPay) SizedBox(width: t.spacing.sm),
                  ],
                  if (showPay)
                    Expanded(
                      child: AppButton(
                        key: const ValueKey('pos-pay'),
                        label: 'Pay ${formatRupees(payable)}',
                        variant: AppButtonVariant.primary,
                        onPressed: (state.offline || busy) ? null : actions.onPay,
                      ),
                    ),
                ],
              ),
            ),
          if (state.offline)
            Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
              child: Text(
                "Payments can't be taken offline. Reconnect to complete.",
                style: text.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// One group of ticket lines. [heading] is null when nothing is split by seat.
class TicketGroup {
  const TicketGroup(this.heading, this.items);
  final String? heading;
  final List<OrderItemView> items;
}

/// Groups lines by seat for the ticket: "Seat 1", "Seat 2", then "Shared" for
/// lines without a seat. When no line has a seat there is one group with no
/// heading. Courses will replace seats here once `OrderItem` has a course.
List<TicketGroup> groupLinesBySeat(List<OrderItemView> lines) {
  if (lines.every((l) => l.seat == null)) {
    return lines.isEmpty ? const [] : [TicketGroup(null, lines)];
  }
  final bySeat = <int, List<OrderItemView>>{};
  final shared = <OrderItemView>[];
  for (final line in lines) {
    final seat = line.seat;
    if (seat == null) {
      shared.add(line);
    } else {
      bySeat.putIfAbsent(seat, () => []).add(line);
    }
  }
  final seats = bySeat.keys.toList()..sort();
  return [
    for (final s in seats) TicketGroup('Seat $s', bySeat[s]!),
    if (shared.isNotEmpty) TicketGroup('Shared', shared),
  ];
}

class _MenuAction {
  const _MenuAction(this.key, this.label, this.icon, this.onTap);
  final String key;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _Header extends StatelessWidget {
  const _Header({required this.order, required this.menu});

  final OrderView order;
  final List<_MenuAction> menu;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final title = order.table == null ? OrderTypes.label(order.type) : 'Table ${order.table!.name}';
    final opened = order.openedAt;
    final minutes = opened == null ? null : DateTime.now().difference(opened).inMinutes;
    final facts = <(IconData?, String)>[
      if (order.table != null) (Icons.group_outlined, order.covers == 1 ? '1 guest' : '${order.covers} guests'),
      if (minutes != null) (Icons.schedule, minutes < 1 ? 'just now' : '$minutes min'),
      (null, 'Order ${order.orderNumber}'),
      if (order.waiter != null) (null, order.waiter!.name),
    ];
    final muted = text.bodySmall;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleLarge, overflow: TextOverflow.ellipsis),
              SizedBox(height: t.spacing.xs / 2),
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.xs / 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (icon, label) in facts)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: t.typography.body.size, color: t.color.content.secondary),
                          SizedBox(width: t.spacing.xs / 2),
                        ],
                        Text(label, style: muted),
                      ],
                    ),
                ],
              ),
              if (order.isHeld || order.tab != null) ...[
                SizedBox(height: t.spacing.xs),
                Wrap(
                  spacing: t.spacing.xs,
                  runSpacing: t.spacing.xs,
                  children: [
                    if (order.isHeld) const StatusBadge(label: 'Held', tone: StatusTone.warning),
                    if (order.tab case final tab?)
                      StatusBadge(
                        label: 'Tab ${tab.number} · ${formatRupees(tab.spentValue)} / ${formatRupees(tab.tabLimitValue)}',
                        tone: tab.nearLimit ? StatusTone.warning : StatusTone.neutral,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (menu.isNotEmpty)
          PopupMenuButton<_MenuAction>(
            key: const ValueKey('pos-ticket-more'),
            tooltip: 'More actions',
            icon: const Icon(Icons.more_horiz),
            style: IconButton.styleFrom(minimumSize: Size.square(context.ext.controlMd)),
            onSelected: (a) => a.onTap(),
            itemBuilder: (_) => [
              for (final a in menu)
                PopupMenuItem<_MenuAction>(
                  key: ValueKey(a.key),
                  value: a,
                  height: PosTokens.tillTarget,
                  child: Row(
                    children: [
                      Icon(a.icon, size: t.typography.title.size),
                      SizedBox(width: t.spacing.sm),
                      Text(a.label),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, t.spacing.xs),
      child: Text(label.toUpperCase(), style: Theme.of(context).textTheme.labelMedium),
    );
  }
}

/// One ticket line: qty box, name, size · seat, note, status; tap for the panel.
class _LineRow extends StatelessWidget {
  const _LineRow({super.key, required this.item, required this.held, required this.onTap});

  final OrderItemView item;
  final bool held;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final details = [
      if (item.variantName != null && item.variantName!.isNotEmpty) item.variantName!,
      if (item.modifierSummary.isNotEmpty) item.modifierSummary,
      if (item.seat != null) 'Seat ${item.seat}',
    ];
    return Semantics(
      button: true,
      label: '${item.quantity} × ${item.name}, ${formatWire(item.total)}. Tap for options',
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: PosTokens.tillTarget),
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: PosTokens.qtyBox,
                height: PosTokens.qtyBox,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pos.sunk,
                  borderRadius: BorderRadius.circular(t.radius.sm),
                ),
                child: Text('${item.quantity}', style: text.labelLarge),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: text.labelLarge),
                    if (details.isNotEmpty) Text(details.join(' · '), style: text.bodySmall),
                    if (item.note != null && item.note!.isNotEmpty)
                      Text('Note: ${item.note}', style: text.bodySmall),
                    SizedBox(height: t.spacing.xs),
                    Wrap(
                      spacing: t.spacing.xs,
                      runSpacing: t.spacing.xs,
                      children: [
                        LineStatusBadge(item: item, held: held),
                        if (item.hasHappyHour) BrassBadge(label: 'Happy hour −${item.happyHourPercent}%'),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Text(formatWire(item.total), style: text.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// Icon-only till action, 56 × 56 (Print).
class _SquareAction extends StatelessWidget {
  const _SquareAction({super.key, required this.icon, required this.tooltip, this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox.square(
      dimension: PosTokens.tillTarget,
      child: IconButton.outlined(
        tooltip: tooltip,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          side: BorderSide(color: t.color.border.strong, width: t.borderWidth.hairline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius.md)),
        ),
        onPressed: onPressed,
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  const _PendingRow({required this.line});

  final PendingLine line;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
      child: Row(
        children: [
          SizedBox.square(
            dimension: PosTokens.qtyBox / 2,
            child: CircularProgressIndicator(strokeWidth: t.borderWidth.thick),
          ),
          SizedBox(width: t.spacing.sm),
          Expanded(child: Text('${line.quantity} × ${line.name}', style: text.bodyMedium)),
          Text('Adding…', style: text.labelSmall),
        ],
      ),
    );
  }
}

/// Subtotal, discount, service, tax and total in a sunk box.
class _Totals extends StatelessWidget {
  const _Totals({required this.order});

  final OrderView order;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final totals = order.totals;
    final taxNames = {for (final line in totals.taxBreakdown) line.name}.join(' · ');
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(color: pos.sunk, borderRadius: BorderRadius.circular(t.radius.md)),
      child: Column(
        children: [
          _TotalRow(label: 'Subtotal', value: formatWire(totals.subtotal)),
          if (totals.discountTotal != '0.00')
            _TotalRow(label: 'Discount', value: '−${formatWire(totals.discountTotal)}'),
          if (totals.serviceCharge != '0.00')
            _TotalRow(label: 'Service charge', value: formatWire(totals.serviceCharge)),
          _TotalRow(label: taxNames.isEmpty ? 'Tax' : taxNames, value: formatWire(totals.taxTotal)),
          if (totals.roundOff != '0.00') _TotalRow(label: 'Round off', value: formatWire(totals.roundOff)),
          SizedBox(height: t.spacing.xs),
          _TotalRow(label: 'Total', value: formatWire(totals.grandTotal), strong: true),
          if (totals.paidValue > 0) ...[
            _TotalRow(label: 'Paid', value: formatWire(totals.paid)),
            _TotalRow(label: 'Due', value: formatWire(totals.due), strong: true),
          ],
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final style = strong ? text.titleLarge : text.bodySmall;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.tokens.spacing.xs / 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Keeps the seat cycle in one place: null → 1 → 2 … → covers → 1.
int nextSeat(int? current, int covers) {
  final max = covers < 1 ? 1 : covers;
  if (current == null || current >= max) return 1;
  return current + 1;
}
