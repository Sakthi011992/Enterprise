import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';
import 'new_tenant_dialog.dart';
import 'tenant_detail_panel.dart';

/// `/platform/tenants`: the tenants table (cards below 1000 px) with filters, the plan-request inbox, the New
/// tenant dialog and the detail panel of the selected tenant.
class PlatformTenantsScreen extends ConsumerStatefulWidget {
  const PlatformTenantsScreen({super.key});

  @override
  ConsumerState<PlatformTenantsScreen> createState() => _PlatformTenantsScreenState();
}

class _PlatformTenantsScreenState extends ConsumerState<PlatformTenantsScreen> {
  String? _selectedId;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _newTenant() async {
    final l = context.pltL10n;
    final created = await showNewTenantDialog(context);
    if (created == null || !mounted) return;
    ref.invalidate(platformTenantsProvider);
    setState(() => _selectedId = created.tenantId);
    showAppToast(context, l.plt_toast_tenant_created);
  }

  Future<void> _decide(PlanRequest r, bool approve) async {
    final l = context.pltL10n;
    try {
      await ref.read(platformTenantsRepositoryProvider).decidePlanRequest(r.id, approve: approve);
      ref.invalidate(platformPlanRequestsProvider);
      ref.invalidate(platformTenantsProvider);
      if (!mounted) return;
      showAppToast(context, approve ? l.plt_toast_request_approved : l.plt_toast_request_rejected);
    } catch (e) {
      if (mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final isSuper = ref.watch(platformSessionProvider).isSuperAdmin;
    final list = ref.watch(platformTenantsProvider);
    final requests = ref.watch(platformPlanRequestsProvider).valueOrNull ?? const <PlanRequest>[];
    final count = list.valueOrNull?.count;
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= pltWideBreakpoint;
      final selected = _selectedId;
      final table = _tableCard(l, t, list, wide);
      final detail = selected == null ? null : TenantDetailPanel(key: ValueKey('plt-detail-$selected'), tenantId: selected);
      return ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Text(
                count == null ? l.plt_tenants_title : l.plt_tenants_title_count(count),
                key: const ValueKey('plt-tenants-title'),
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: t.color.content.primary),
              ),
              if (isSuper)
                AppButton(
                  key: const ValueKey('plt-new-tenant'),
                  label: l.plt_new_tenant,
                  variant: AppButtonVariant.primary,
                  onPressed: _newTenant,
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          if (requests.isNotEmpty) ...[
            _requestsCard(l, t, requests, isSuper),
            SizedBox(height: t.spacing.md),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: table),
                if (detail != null) ...[
                  SizedBox(width: t.spacing.md),
                  SizedBox(width: 400, child: detail),
                ],
              ],
            )
          else ...[
            table,
            if (detail != null) ...[
              SizedBox(height: t.spacing.md),
              detail,
            ],
          ],
        ],
      );
    });
  }

  Widget _requestsCard(AppLocalizations l, ThemeTokens t, List<PlanRequest> requests, bool canDecide) {
    return AppCard(
      key: const ValueKey('plt-requests'),
      title: l.plt_requests_title(requests.length),
      child: Column(
        children: [
          for (final r in requests)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r.tenantName} · ${pltPlanRequestLabel(l, r)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (r.note != null && r.note!.isNotEmpty) PltMuted(r.note!),
                      ],
                    ),
                  ),
                  if (canDecide) ...[
                    AppButton(
                      key: ValueKey('plt-req-approve-${r.id}'),
                      label: l.plt_approve,
                      variant: AppButtonVariant.primary,
                      onPressed: () => _decide(r, true),
                    ),
                    AppButton(
                      key: ValueKey('plt-req-reject-${r.id}'),
                      label: l.plt_reject,
                      onPressed: () => _decide(r, false),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _filters(AppLocalizations l, ThemeTokens t) {
    final filters = ref.watch(tenantFiltersProvider);
    final catalog = ref.watch(platformCatalogProvider).valueOrNull;
    final planItems = <AppSelectItem<String>>[
      AppSelectItem('', l.plt_filter_all_plans),
      if (catalog != null) for (final p in catalog.plans) AppSelectItem(p.key, p.name),
    ];
    final plan = planItems.any((i) => i.value == filters.plan) ? filters.plan : '';
    final statusItems = <AppSelectItem<String>>[
      AppSelectItem('', l.plt_filter_all_statuses),
      for (final s in TenantStatuses.all) AppSelectItem(s, pltStatusFilterLabel(l, s)),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        SizedBox(
          width: 260,
          child: AppTextField(
            key: const ValueKey('plt-tenant-search'),
            label: l.plt_search,
            hint: l.plt_search_hint,
            controller: _search,
            onChanged: (v) => ref.read(tenantFiltersProvider.notifier).state = filters.copyWith(query: v.trim()),
          ),
        ),
        SizedBox(
          width: 180,
          child: AppSelect<String>(
            key: const ValueKey('plt-filter-plan'),
            label: l.plt_filter_plan,
            value: plan,
            items: planItems,
            onChanged: (v) => ref.read(tenantFiltersProvider.notifier).state = filters.copyWith(plan: v ?? ''),
          ),
        ),
        SizedBox(
          width: 200,
          child: AppSelect<String>(
            key: const ValueKey('plt-filter-status'),
            label: l.plt_filter_status,
            value: filters.status,
            items: statusItems,
            onChanged: (v) => ref.read(tenantFiltersProvider.notifier).state = filters.copyWith(status: v ?? ''),
          ),
        ),
      ],
    );
  }

  Widget _tableCard(AppLocalizations l, ThemeTokens t, AsyncValue<TenantList> list, bool wide) {
    final now = ref.watch(platformClockProvider)();
    Widget body;
    final data = list.valueOrNull;
    if (data == null) {
      body = list.hasError
          ? ErrorState(message: pltErrorMessage(l, list.error!), onRetry: () => ref.invalidate(platformTenantsProvider))
          : const PltLoading();
    } else if (data.rows.isEmpty) {
      body = EmptyState(key: const ValueKey('plt-tenants-empty'), title: l.plt_tenants_empty, icon: Icons.business_outlined);
    } else {
      body = wide ? _table(l, t, data.rows, now) : _cards(l, t, data.rows, now);
    }
    return AppCard(
      key: const ValueKey('plt-tenants-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filters(l, t),
          SizedBox(height: (t.spacing.md)),
          body,
        ],
      ),
    );
  }

  Widget _plan(AppLocalizations l, TenantRow r) {
    final extra = r.addons.isEmpty ? '' : ' + ${l.plt_addons_count(r.addons.length)}';
    final trial = r.status == TenantStatuses.trial ? ' ${l.plt_plan_trial_suffix}' : '';
    return Text('${r.planName}$trial$extra');
  }

  Widget _healthBadge(AppLocalizations l, TenantRow r) =>
      StatusBadge(label: pltHealthText(l, r.health, r.healthText), tone: pltHealthTone(r.health));

  Widget _statusBadge(AppLocalizations l, TenantRow r) =>
      StatusBadge(label: pltStatusLabel(l, r), tone: pltStatusTone(r.status));

  Widget _table(AppLocalizations l, ThemeTokens t, List<TenantRow> rows, DateTime now) {
    final header = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: (t.color.content.secondary));
    Widget cell(int flex, Widget child) => Expanded(flex: flex, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child));
    return Column(
      key: const ValueKey('plt-tenants-table'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            cell(3, Text(l.plt_col_tenant, style: header)),
            cell(3, Text(l.plt_col_plan, style: header)),
            cell(1, Text(l.plt_col_outlets, style: header)),
            cell(2, Text(l.plt_col_mrr, style: header)),
            cell(3, Text(l.plt_col_health, style: header)),
            cell(3, Text(l.plt_col_status, style: header)),
            cell(2, Text(l.plt_col_last_active, style: header)),
          ]),
        ),
        const Divider(height: 1),
        for (final r in rows)
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ValueKey('plt-tenant-row-${r.id}'),
              onTap: () => setState(() => _selectedId = r.id),
              child: Container(
                color: r.id == _selectedId ? (t.color.background.surface) : null,
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  cell(
                    3,
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      PltMuted(r.city),
                    ]),
                  ),
                  cell(3, _plan(l, r)),
                  cell(1, Text('${r.outlets}')),
                  cell(2, Text(pltMoney(r.mrr))),
                  cell(3, Align(alignment: Alignment.centerLeft, child: _healthBadge(l, r))),
                  cell(3, Align(alignment: Alignment.centerLeft, child: _statusBadge(l, r))),
                  cell(2, Text(pltAgo(l, r.lastActiveAt, now))),
                ]),
              ),
            ),
          ),
      ],
    );
  }

  Widget _cards(AppLocalizations l, ThemeTokens t, List<TenantRow> rows, DateTime now) {
    return Column(
      key: const ValueKey('plt-tenants-cards'),
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: ValueKey('plt-tenant-row-${r.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _selectedId = r.id),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: (t.color.border.subtle)),
                    borderRadius: BorderRadius.circular(12),
                    color: r.id == _selectedId ? (t.color.background.surface) : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      PltMuted('${r.city} · ${r.outlets} · ${pltMoney(r.mrr)}'),
                      const SizedBox(height: 6),
                      _plan(l, r),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 4, children: [_healthBadge(l, r), _statusBadge(l, r)]),
                      const SizedBox(height: 4),
                      PltMuted(pltAgo(l, r.lastActiveAt, now)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
