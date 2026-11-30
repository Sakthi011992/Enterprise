import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/crm_models.dart';
import '../data/crm_providers.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';
import 'crm_widgets.dart';
import 'customer_dialogs.dart';
import 'customer_form.dart';

/// From this width the edit drawer sits beside the list; below it opens a page.
const double crmSplitBreakpoint = 1000;

/// The Customers tab of `/customers`: search, tier and segment filters, the
/// list, and the edit drawer (board `Customers`).
class CustomersTab extends ConsumerStatefulWidget {
  const CustomersTab({super.key, this.csvPicker});

  /// Test hook for the import dialog's file picker.
  final CsvPicker? csvPicker;

  @override
  ConsumerState<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends ConsumerState<CustomersTab> {
  CrmCustomerQuery _query = const CrmCustomerQuery();
  final _search = TextEditingController();
  Timer? _debounce;

  /// Drawer state: a customer id being edited, or [_newKey] for a new profile.
  String? _drawer;
  static const _newKey = '\u0000new';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = _query.copyWith(q: text, page: 1));
    });
  }

  void _refresh() => ref.invalidate(crmCustomersProvider);

  CrmCustomer? _drawerCustomer(List<CrmCustomer> rows) {
    final id = _drawer;
    if (id == null || id == _newKey) return null;
    for (final c in rows) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _open(CrmCustomer c, {required bool wide}) {
    if (wide) {
      setState(() => _drawer = c.id);
    } else {
      _openPage(c);
    }
  }

  void _openPage(CrmCustomer? c) {
    final canEdit = ref.read(canProvider((Perm.crmCustomers, AccessLevel.edit)));
    final canLoyalty = ref.read(canProvider((Perm.crmLoyalty, AccessLevel.edit)));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (pageContext) => Scaffold(
          appBar: AppBar(title: Text(c == null ? pageContext.crmL10n.crm_form_new_title : c.name)),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(pageContext.tokens.spacing.md),
              child: CustomerFormPanel(
                customer: c,
                canEdit: canEdit,
                canLoyalty: canLoyalty,
                onSaved: (_) {
                  _refresh();
                  Navigator.of(pageContext).pop();
                },
                onClose: () => Navigator.of(pageContext).pop(),
                onAdjustPoints: c == null ? null : () => _adjust(c, pop: pageContext),
                onErase: c == null ? null : () => _erase(c, pop: pageContext),
                onVisitHistory: c == null ? null : () => _history(c),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _history(CrmCustomer c) => context.go('/customers/${c.id}');

  Future<void> _adjust(CrmCustomer c, {BuildContext? pop}) async {
    final updated = await showAdjustPointsDialog(context, customer: c);
    if (updated == null || !mounted) return;
    _refresh();
    if (pop != null && pop.mounted) Navigator.of(pop).pop();
  }

  Future<void> _erase(CrmCustomer c, {BuildContext? pop}) async {
    final erased = await showEraseDialog(context, customer: c);
    if (erased == null || !mounted) return;
    _refresh();
    if (pop != null && pop.mounted) Navigator.of(pop).pop();
    // The drawer still holds the old name and phone, so close it.
    if (pop == null) setState(() => _drawer = null);
  }

  Future<void> _import() async {
    final result = await showImportDialog(context, pick: widget.csvPicker);
    if (result != null && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.crmL10n;
    final canEdit = can(ref, Perm.crmCustomers, AccessLevel.edit);
    final canLoyalty = can(ref, Perm.crmLoyalty, AccessLevel.edit);
    final config = ref.watch(crmConfigProvider).valueOrNull ?? const CrmConfig();
    final page = ref.watch(crmCustomersProvider(_query));

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= crmSplitBreakpoint;
      final rows = page.valueOrNull?.data ?? const <CrmCustomer>[];
      final total = page.valueOrNull?.total ?? 0;
      final drawerCustomer = _drawerCustomer(rows);
      final drawerOpen = wide && _drawer != null && (_drawer == _newKey || drawerCustomer != null);

      final list = AppCard(
        padding: EdgeInsets.all(t.spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(context, config, canEdit, wide),
            SizedBox(height: t.spacing.md),
            AppDataTable<CrmCustomer>(
              columns: [
                AppColumn(label: l.crm_col_customer, cell: _customerCell),
                AppColumn(label: l.crm_col_tier, width: 110, cell: (r) => CrmTierBadge(tier: r.tier)),
                AppColumn(
                  label: l.crm_col_points,
                  width: 90,
                  numeric: true,
                  cell: (r) => Text(formatCount(r.pointsBalance)),
                ),
                AppColumn(
                  label: l.crm_col_visits,
                  width: 80,
                  numeric: true,
                  cell: (r) => Text(formatCount(r.visits)),
                ),
                AppColumn(
                  label: l.crm_col_spend,
                  width: 130,
                  numeric: true,
                  cell: (r) => Text(formatWire(r.lifetimeSpend)),
                ),
                AppColumn(
                  label: l.crm_col_last_visit,
                  width: 100,
                  cell: (r) => Text(crmLastVisitLabel(l, r.lastVisitAt)),
                ),
                AppColumn(
                  label: l.crm_col_actions,
                  width: 150,
                  cell: (r) => _actions(context, r, canEdit, wide),
                ),
              ],
              rows: rows,
              loading: page.isLoading && !page.hasValue,
              error: page.hasError && !page.hasValue ? crmErrorMessage(l, page.error!) : null,
              onRetry: _refresh,
              onRowTap: (r) => _open(r, wide: wide),
              selected: {
                for (final r in rows)
                  if (r.id == _drawer) r,
              },
              empty: _empty(context, canEdit),
            ),
            if (total > _query.pageSize) _pager(context, total),
          ],
        ),
      );

      if (!drawerOpen) return SingleChildScrollView(padding: EdgeInsets.all(t.spacing.md), child: list);
      return Padding(
        padding: EdgeInsets.all(t.spacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: SingleChildScrollView(child: list)),
            SizedBox(width: t.spacing.md),
            SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: CustomerFormPanel(
                  key: ValueKey('crm-drawer-${_drawer ?? ''}'),
                  customer: drawerCustomer,
                  canEdit: canEdit,
                  canLoyalty: canLoyalty,
                  onSaved: (saved) {
                    _refresh();
                    setState(() => _drawer = _drawer == _newKey ? null : saved.id);
                  },
                  onClose: () => setState(() => _drawer = null),
                  onAdjustPoints: drawerCustomer == null ? null : () => _adjust(drawerCustomer),
                  onErase: drawerCustomer == null ? null : () => _erase(drawerCustomer),
                  onVisitHistory: drawerCustomer == null ? null : () => _history(drawerCustomer),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _toolbar(BuildContext context, CrmConfig config, bool canEdit, bool wide) {
    final t = context.tokens;
    final l = context.crmL10n;
    final tiers = config.tiers;
    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.sm,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 260,
          child: AppTextField(
            key: const ValueKey('crm-search'),
            label: l.crm_search_label,
            hint: l.crm_search_hint,
            controller: _search,
            prefix: const Icon(Icons.search),
            onChanged: _onSearch,
          ),
        ),
        SizedBox(
          width: 170,
          child: AppSelect<String>(
            key: const ValueKey('crm-tier-filter'),
            label: l.crm_filter_tier,
            value: _query.tier,
            items: [
              AppSelectItem('', l.crm_tier_all),
              for (final tier in tiers) AppSelectItem(tier.key, tier.name),
            ],
            onChanged: (v) => setState(() => _query = _query.copyWith(tier: v ?? '', page: 1)),
          ),
        ),
        SizedBox(
          width: 220,
          child: AppSelect<String>(
            key: const ValueKey('crm-segment-filter'),
            label: l.crm_filter_segment,
            value: _query.segment,
            items: [
              AppSelectItem(CrmSegments.all, crmSegmentLabel(l, CrmSegments.all)),
              AppSelectItem(CrmSegments.birthdayWeek, crmSegmentLabel(l, CrmSegments.birthdayWeek)),
              AppSelectItem(
                CrmSegments.lapsed,
                crmSegmentLabel(l, CrmSegments.lapsed, lapsedDays: config.lapsedDays),
              ),
            ],
            onChanged: (v) => setState(() => _query = _query.copyWith(segment: v ?? '', page: 1)),
          ),
        ),
        if (canEdit)
          AppButton(
            key: const ValueKey('crm-import'),
            label: l.crm_import_button,
            icon: Icons.upload_file,
            onPressed: _import,
          ),
        if (canEdit)
          AppButton(
            key: const ValueKey('crm-new-customer'),
            label: l.crm_new_customer,
            icon: Icons.person_add_alt_1,
            variant: AppButtonVariant.primary,
            onPressed: () {
              if (wide) {
                setState(() => _drawer = _newKey);
              } else {
                _openPage(null);
              }
            },
          ),
      ],
    );
  }

  Widget _customerCell(CrmCustomer r) {
    final t = context.tokens;
    final l = context.crmL10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(
          r.erased ? l.crm_erased_badge : (r.phoneMasked ?? l.crm_no_phone),
          style: TextStyle(color: t.color.content.secondary, fontSize: 12),
        ),
      ],
    );
  }

  Widget _actions(BuildContext context, CrmCustomer r, bool canEdit, bool wide) {
    final l = context.crmL10n;
    return Wrap(
      spacing: 4,
      children: [
        if (!r.erased)
          AppButton(
            key: ValueKey('crm-edit-${r.id}'),
            label: canEdit ? l.crm_edit : l.crm_view,
            size: AppControlSize.sm,
            onPressed: () => _open(r, wide: wide),
          ),
        AppButton(
          key: ValueKey('crm-details-${r.id}'),
          label: l.crm_details,
          size: AppControlSize.sm,
          variant: AppButtonVariant.ghost,
          onPressed: () => _history(r),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context, bool canEdit) {
    final l = context.crmL10n;
    final filtered = _query.q.trim().isNotEmpty || _query.tier.isNotEmpty || _query.segment.isNotEmpty;
    return EmptyState(
      key: const ValueKey('crm-empty'),
      title: filtered ? l.crm_empty_filtered_title : l.crm_empty_title,
      message: filtered ? l.crm_empty_filtered_message : l.crm_empty_message,
      icon: Icons.people_outline,
    );
  }

  Widget _pager(BuildContext context, int total) {
    final t = context.tokens;
    final l = context.crmL10n;
    final from = (_query.page - 1) * _query.pageSize + 1;
    final to = (_query.page * _query.pageSize).clamp(0, total).toInt();
    return Padding(
      padding: EdgeInsets.only(top: t.spacing.md),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l.crm_pager_range(from, to, total),
              key: const ValueKey('crm-pager-range'),
              style: TextStyle(color: t.color.content.secondary),
            ),
          ),
          AppButton(
            key: const ValueKey('crm-page-prev'),
            label: l.crm_pager_prev,
            size: AppControlSize.sm,
            onPressed: _query.page > 1 ? () => setState(() => _query = _query.copyWith(page: _query.page - 1)) : null,
          ),
          SizedBox(width: t.spacing.sm),
          AppButton(
            key: const ValueKey('crm-page-next'),
            label: l.crm_pager_next,
            size: AppControlSize.sm,
            onPressed: to < total ? () => setState(() => _query = _query.copyWith(page: _query.page + 1)) : null,
          ),
        ],
      ),
    );
  }
}
