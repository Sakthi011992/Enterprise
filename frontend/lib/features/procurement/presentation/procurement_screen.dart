import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../inventory/data/json_read.dart';
import '../../inventory/domain/periods.dart';
import '../../inventory/presentation/widgets/ink_widgets.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/procurement_models.dart';
import '../data/procurement_repository.dart';
import 'tabs/debit_notes_tab.dart';
import 'tabs/vendors_tab.dart';

enum _View { orders, received, vendors, debitNotes }

/// Filters on the orders list. Due today is worked out on the phone.
enum PoFilter { all, draft, sent, dueToday, partReceived, mismatch, received }

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

bool poMatches(PoSummary p, PoFilter f, DateTime now) => switch (f) {
      PoFilter.all => p.status != PoStatus.cancelled,
      PoFilter.draft => p.status == PoStatus.draft || p.status == PoStatus.pendingApproval || p.status == PoStatus.approved,
      PoFilter.sent => p.status == PoStatus.sent,
      PoFilter.dueToday => isDueToday(p, now),
      PoFilter.partReceived => p.status == PoStatus.partlyReceived,
      PoFilter.mismatch => p.status == PoStatus.invoiceMismatch,
      PoFilter.received => p.status == PoStatus.received,
    };

/// Sent or partly received, and due today or earlier.
bool isDueToday(PoSummary p, DateTime now) {
  final due = p.dueDate;
  if (due == null) return false;
  if (p.status != PoStatus.sent && p.status != PoStatus.partlyReceived) return false;
  final local = due.toLocal();
  return _sameDay(local, now) || local.isBefore(DateTime(now.year, now.month, now.day));
}

/// Open = not yet fully received or cancelled.
bool _isOpen(PoSummary p) =>
    p.status != PoStatus.received && p.status != PoStatus.cancelled;

final _poDetailProvider = FutureProvider.autoDispose.family<PoView, String>(
  (ref, id) => ref.watch(procurementRepositoryProvider).purchaseOrder(id),
);

/// Menu & stock > Purchasing. Orders (status pills with counts, list with the
/// PO beside it, Receive goods in one tap), goods received, vendors and debit
/// notes. A below-par banner leads to the ready reorder drafts.
class ProcurementScreen extends ConsumerStatefulWidget {
  const ProcurementScreen({super.key});

  @override
  ConsumerState<ProcurementScreen> createState() => _ProcurementScreenState();
}

class _ProcurementScreenState extends ConsumerState<ProcurementScreen> {
  _View _view = _View.orders;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final canRequest = can(ref, Perm.stockPurchaseOrders, AccessLevel.request);
    final reorder = ref.watch(reorderSuggestionsProvider(null)).valueOrNull ?? const <ReorderSuggestion>[];
    final orders = ref.watch(purchaseOrdersProvider(null)).valueOrNull?.items ?? const <PoSummary>[];
    final open = [for (final p in orders) if (_isOpen(p)) p];
    final onOrder = open.fold<num>(0, (sum, p) => sum + decimalValue(p.total));
    final phone = MediaQuery.sizeOf(context).width < 600;
    final vendorsWithDrafts = {for (final r in reorder) r.vendor?.id ?? ''}.length;

    final Widget body = switch (_view) {
      _View.orders => _PurchaseOrdersTab(
          banner: reorder.isEmpty || !canRequest
              ? null
              : InlineAlert(
                  key: const ValueKey('po-below-par'),
                  tone: StatusTone.warning,
                  message: '${reorder.length} items are below par. Draft orders for '
                      '$vendorsWithDrafts ${vendorsWithDrafts == 1 ? 'vendor is' : 'vendors are'} ready to check.',
                  actionLabel: 'Review drafts',
                  onAction: () => context.go('/procurement/reorder'),
                ),
        ),
      _View.received => const _GoodsReceivedTab(),
      _View.vendors => const VendorsTab(),
      _View.debitNotes => const DebitNotesTab(),
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: phone && canRequest && _view == _View.orders
          ? FloatingActionButton.extended(
              key: const ValueKey('po-new-fab'),
              onPressed: () => context.go('/procurement/po/new'),
              icon: const Icon(Icons.add),
              label: const Text('New order'),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Purchasing',
            breadcrumb: open.isEmpty ? null : '${open.length} open order${open.length == 1 ? '' : 's'} · ${formatRupees(onOrder)} on order',
            actions: [
              if (canRequest)
                AppButton(
                  key: const ValueKey('po-suggest'),
                  label: 'Suggest reorder',
                  icon: Icons.auto_awesome_outlined,
                  onPressed: () => context.go('/procurement/reorder'),
                ),
              if (canRequest && !phone)
                AppButton(
                  key: const ValueKey('po-new'),
                  label: 'New order',
                  icon: Icons.add,
                  variant: AppButtonVariant.primary,
                  onPressed: () => context.go('/procurement/po/new'),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppSegmentedBar(segments: [
                  for (final (v, label, short) in const [
                    (_View.orders, 'Orders', 'Orders'),
                    (_View.received, 'Goods received', 'Received'),
                    (_View.vendors, 'Vendors', 'Vendors'),
                    (_View.debitNotes, 'Debit notes', 'Debit'),
                  ])
                    AppSegment(
                      key: ValueKey('po-view-${v.name}'),
                      label: phone ? short : label,
                      selected: _view == v,
                      onTap: () => setState(() => _view = v),
                    ),
                ]),
                SizedBox(height: t.spacing.sm),
                Expanded(child: body),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Orders: status pills with counts, a list, and the selected PO beside it
/// (a sheet on phones).
class _PurchaseOrdersTab extends ConsumerStatefulWidget {
  const _PurchaseOrdersTab({this.banner});

  final Widget? banner;

  @override
  ConsumerState<_PurchaseOrdersTab> createState() => _PurchaseOrdersTabState();
}

class _PurchaseOrdersTabState extends ConsumerState<_PurchaseOrdersTab> {
  static const _labels = {
    PoFilter.all: 'All',
    PoFilter.draft: 'Draft',
    PoFilter.sent: 'Sent',
    PoFilter.dueToday: 'Due today',
    PoFilter.partReceived: 'Part received',
    PoFilter.mismatch: 'Disputed',
    PoFilter.received: 'Received',
  };

  PoFilter _filter = PoFilter.all;
  String? _selectedId;
  bool _panelClosed = false;

  Future<void> _open(PoSummary po, bool wide) async {
    if (wide) {
      setState(() {
        _selectedId = po.id;
        _panelClosed = false;
      });
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pos.card,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PoDetailPanel(po: po, onClose: () => Navigator.pop(sheet)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final wide = MediaQuery.sizeOf(context).width >= BackOfficeTokens.sideBreakpoint;
    final async = ref.watch(purchaseOrdersProvider(null));
    final all = async.valueOrNull?.items ?? const <PoSummary>[];
    final rows = [for (final p in all) if (poMatches(p, _filter, now)) p];
    final selected = all.where((p) => p.id == _selectedId).firstOrNull ??
        (wide && !_panelClosed ? rows.firstOrNull : null);
    final showPanel = wide && selected != null;

    Widget list() {
      if (async.isLoading && !async.hasValue) return const Center(child: CircularProgressIndicator());
      if (async.hasError && !async.hasValue) {
        return ErrorState(
          message: ApiError.from(async.error!).message,
          onRetry: () => ref.invalidate(purchaseOrdersProvider(null)),
        );
      }
      if (rows.isEmpty) {
        return const EmptyState(
          title: 'No purchase orders here',
          message: 'Create one, or check the reorder drafts for items below par.',
          icon: Icons.local_shipping_outlined,
        );
      }
      return LayoutBuilder(builder: (context, c) {
        final full = c.maxWidth >= 600;
        final muted = text.labelMedium?.copyWith(color: t.color.content.secondary);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: context.pos.card,
            borderRadius: BorderRadius.circular(t.radius.lg),
            border: Border.all(color: context.pos.cardBorder),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radius.lg),
            child: Column(children: [
              if (full) ...[
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                  child: Row(children: [
                    SizedBox(width: BackOfficeTokens.qtyColumn - t.spacing.lg, child: Text('PO', style: muted)),
                    Expanded(child: Text('VENDOR', style: muted)),
                    SizedBox(width: BackOfficeTokens.qtyColumn, child: Text('AMOUNT', style: muted, textAlign: TextAlign.end)),
                    SizedBox(width: t.spacing.lg),
                    SizedBox(width: BackOfficeTokens.qtyColumn - t.spacing.lg, child: Text('DUE', style: muted)),
                    SizedBox(width: BackOfficeTokens.statusColumn, child: Text('STATUS', style: muted)),
                  ]),
                ),
                Divider(height: 1, color: context.pos.cardBorder),
              ],
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: context.pos.cardBorder),
                  itemBuilder: (context, i) {
                    final p = rows[i];
                    final due = isDueToday(p, now) ? 'Today' : shortDay(p.dueDate?.toLocal());
                    final badge = PoStatusBadge(po: p, now: now);
                    return Material(
                      color: showPanel && p.id == selected.id ? context.ext.accentSubtle : Colors.transparent,
                      child: InkWell(
                        key: ValueKey('po-row-${p.id}'),
                        onTap: () => _open(p, wide),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: BackOfficeTokens.rowHeight),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                            child: full
                                ? Row(children: [
                                    SizedBox(
                                      width: BackOfficeTokens.qtyColumn - t.spacing.lg,
                                      child: Text(p.number, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                                    ),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(p.vendor?.name ?? '—',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                                        if (p.location != null)
                                          Text(p.location!.name,
                                              style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                                      ]),
                                    ),
                                    SizedBox(
                                      width: BackOfficeTokens.qtyColumn,
                                      child: Text(formatWire(p.total),
                                          textAlign: TextAlign.end,
                                          style: text.bodyMedium?.copyWith(
                                              fontWeight: FontWeight.w600, fontFeatures: kTabularFigures)),
                                    ),
                                    SizedBox(width: t.spacing.lg),
                                    SizedBox(width: BackOfficeTokens.qtyColumn - t.spacing.lg, child: Text(due)),
                                    SizedBox(
                                      width: BackOfficeTokens.statusColumn,
                                      child: Align(alignment: Alignment.centerLeft, child: badge),
                                    ),
                                  ])
                                : Row(children: [
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(p.vendor?.name ?? '—',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                                        Text('${p.number}${due.isEmpty ? '' : ' · due $due'}',
                                            style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                                      ]),
                                    ),
                                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                      Text(formatWire(p.total),
                                          style: text.bodyLarge?.copyWith(
                                              fontWeight: FontWeight.w700, fontFeatures: kTabularFigures)),
                                      badge,
                                    ]),
                                  ]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      });
    }

    final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.banner != null) ...[widget.banner!, SizedBox(height: t.spacing.sm)],
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final f in PoFilter.values)
            Padding(
              padding: EdgeInsets.only(right: t.spacing.xs),
              child: FilterPill(
                key: ValueKey('po-filter-${f.name}'),
                label: '${_labels[f]} ${all.where((p) => poMatches(p, f, now)).length}',
                selected: _filter == f,
                onSelected: () => setState(() => _filter = f),
              ),
            ),
        ]),
      ),
      SizedBox(height: t.spacing.sm),
      Expanded(child: list()),
    ]);

    if (!showPanel) return left;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: left),
      SizedBox(width: t.spacing.md),
      SizedBox(
        width: BackOfficeTokens.detailWidth,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(t.radius.lg),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.lg),
              border: Border.all(color: context.pos.cardBorder),
            ),
            child: PoDetailPanel(
              key: ValueKey('po-panel-${selected.id}'),
              po: selected,
              onClose: () => setState(() {
                _selectedId = null;
                _panelClosed = true;
              }),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Status badge with "Due today" for sent orders due now. Icon + label.
class PoStatusBadge extends StatelessWidget {
  const PoStatusBadge({super.key, required this.po, required this.now});

  final PoSummary po;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    if (isDueToday(po, now)) return const StatusBadge(label: 'Due today', tone: StatusTone.warning);
    final (label, tone) = switch (po.status) {
      PoStatus.received => ('Received', StatusTone.success),
      PoStatus.invoiceMismatch => ('Disputed', StatusTone.danger),
      PoStatus.partlyReceived => ('Part received', StatusTone.info),
      PoStatus.sent => ('Sent', StatusTone.neutral),
      PoStatus.cancelled => ('Cancelled', StatusTone.neutral),
      PoStatus.pendingApproval => ('Waiting approval', StatusTone.warning),
      _ => (PoStatus.label(po.status), StatusTone.neutral),
    };
    return StatusBadge(label: label, tone: tone);
  }
}

/// Phone number for a wa.me link: digits only, with 91 added to a 10-digit
/// Indian number. Null when there is no usable number.
String? waNumber(String? phone) {
  final digits = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 10) return '91$digits';
  if (digits.length >= 11) return digits;
  return null;
}

/// One purchase order: lines with qty x rate, total, WhatsApp vendor and
/// Receive goods.
class PoDetailPanel extends ConsumerWidget {
  const PoDetailPanel({super.key, required this.po, this.onClose});

  final PoSummary po;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final detail = ref.watch(_poDetailProvider(po.id));
    final vendors = ref.watch(procurementVendorsProvider).valueOrNull ?? const <VendorView>[];
    final vendor = vendors.where((v) => v.id == po.vendor?.id).firstOrNull;
    final wa = waNumber(vendor?.phone);
    final canReceive = can(ref, Perm.stockPurchaseOrders, AccessLevel.request) &&
        (po.status == PoStatus.sent || po.status == PoStatus.partlyReceived);
    final due = po.dueDate == null ? '' : ' · due ${shortDay(po.dueDate!.toLocal())}';

    Future<void> whatsapp(PoView view) async {
      final lines = [
        'Purchase order ${po.number}$due',
        for (final l in view.lines) '- ${l.name}: ${trimQty(l.qty)} ${l.purchaseUnitName}',
        'Total ${formatWire(po.total)}',
      ].join('\n');
      await launchUrl(
        Uri.parse('https://wa.me/$wa?text=${Uri.encodeComponent(lines)}'),
        mode: LaunchMode.externalApplication,
      );
    }

    return Material(
      color: context.pos.card,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.xs, t.spacing.sm),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${po.number} · ${po.vendor?.name ?? ''}',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text('${po.location == null ? '' : 'To ${po.location!.name}'}$due',
                    style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
              ]),
            ),
            PoStatusBadge(po: po, now: DateTime.now()),
            if (onClose != null) AppIconButton(icon: Icons.close, tooltip: 'Close', onPressed: onClose),
          ]),
        ),
        Divider(height: 1, color: context.pos.cardBorder),
        Expanded(
          child: detail.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(
              message: ApiError.from(e).message,
              onRetry: () => ref.invalidate(_poDetailProvider(po.id)),
            ),
            data: (view) => ListView(
              padding: EdgeInsets.all(t.spacing.md),
              children: [
                for (final l in view.lines)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.spacing.sm),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(l.name, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                          Text('${trimQty(l.qty)} ${l.purchaseUnitName} × ${formatWire(l.rate)}',
                              style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                        ]),
                      ),
                      Text(formatWire(l.total),
                          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontFeatures: kTabularFigures)),
                    ]),
                  ),
                Divider(color: context.pos.cardBorder),
                Row(children: [
                  Expanded(child: Text('Total', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                  Text(formatWire(po.total),
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontFeatures: kTabularFigures)),
                ]),
                if (view.note != null && view.note!.isNotEmpty) ...[
                  SizedBox(height: t.spacing.sm),
                  Text('Note: ${view.note}', style: text.bodySmall),
                ],
                SizedBox(height: t.spacing.md),
                Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
                  if (wa != null)
                    AppButton(
                      key: const ValueKey('po-whatsapp'),
                      label: 'WhatsApp vendor',
                      icon: Icons.share_outlined,
                      onPressed: () => whatsapp(view),
                    ),
                  AppButton(
                    key: const ValueKey('po-open'),
                    label: 'Open order',
                    icon: Icons.open_in_new,
                    variant: AppButtonVariant.ghost,
                    onPressed: () => context.go('/procurement/po/${po.id}'),
                  ),
                  if (canReceive)
                    AppButton(
                      key: const ValueKey('po-receive'),
                      label: po.status == PoStatus.partlyReceived ? 'Receive the rest' : 'Receive goods',
                      icon: Icons.move_to_inbox_outlined,
                      variant: AppButtonVariant.primary,
                      onPressed: () => context.go('/procurement/grn/new?poId=${po.id}'),
                    ),
                ]),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// "12.000" -> "12", "2.500" -> "2.5".
String trimQty(String qty) {
  final v = num.tryParse(qty);
  if (v == null) return qty;
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// Goods received notes. Row tap opens the GRN.
class _GoodsReceivedTab extends ConsumerWidget {
  const _GoodsReceivedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goodsReceivedProvider);
    return AppDataTable<GrnSummary>(
      columns: [
        AppColumn<GrnSummary>(label: 'GRN', cell: (r) => Text(r.number)),
        AppColumn<GrnSummary>(label: 'PO', cell: (r) => Text(r.poNumber ?? '-')),
        AppColumn<GrnSummary>(label: 'Vendor', cell: (r) => Text(r.vendor?.name ?? '-')),
        AppColumn<GrnSummary>(label: 'Into', cell: (r) => Text(r.location?.name ?? '-')),
        AppColumn<GrnSummary>(label: 'Received', cell: (r) => Text(shortDay(r.receivedOn))),
        AppColumn<GrnSummary>(
          label: 'Invoice',
          numeric: true,
          cell: (r) => Text(formatWire(r.invoiceValue)),
        ),
        AppColumn<GrnSummary>(
          label: 'Payable',
          numeric: true,
          cell: (r) => Text(formatWire(r.payable)),
        ),
        AppColumn<GrnSummary>(
          label: 'Status',
          cell: (r) => StatusBadge(
            label: r.mismatch
                ? 'Mismatch'
                : (r.status == GrnStatuses.draft ? 'Draft' : 'Posted'),
            tone: r.mismatch
                ? StatusTone.danger
                : (r.status == GrnStatuses.draft ? StatusTone.neutral : StatusTone.success),
          ),
        ),
      ],
      rows: async.valueOrNull ?? const <GrnSummary>[],
      loading: async.isLoading && !async.hasValue,
      error: async.hasError && !async.hasValue ? ApiError.from(async.error!).message : null,
      onRetry: () => ref.invalidate(goodsReceivedProvider),
      onRowTap: (r) => context.go('/procurement/grn/${r.id}'),
      empty: const EmptyState(
        title: 'Nothing received yet',
        message: 'Receive a delivery against a sent purchase order.',
        icon: Icons.inventory_outlined,
      ),
    );
  }
}
