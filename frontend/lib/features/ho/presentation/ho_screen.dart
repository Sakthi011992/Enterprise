import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../outlets/data/outlets_models.dart' show OutletKind, OutletOwnership;
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../data/ho_models.dart';
import '../data/ho_providers.dart';
import '../data/ho_repository.dart';
import 'mo_l10n.dart';

/// `/ho`: the consolidated head office dashboard (PLAN 2.6 and 2.7). Needs
/// `ho.view`; `ho.view` EDIT also decides approvals from every outlet.
class HoScreen extends ConsumerStatefulWidget {
  const HoScreen({super.key});

  @override
  ConsumerState<HoScreen> createState() => _HoScreenState();
}

class _HoScreenState extends ConsumerState<HoScreen> {
  final _from = TextEditingController();
  final _to = TextEditingController();
  String? _customError;
  bool _exporting = false;
  String? _deciding;

  @override
  void initState() {
    super.initState();
    // Looking at head office marks the session "All outlets" until an outlet is picked.
    Future.microtask(() {
      if (mounted) ref.read(headOfficeProvider.notifier).state = true;
    });
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(hoOutletsProvider);
    ref.invalidate(hoSummaryProvider);
    ref.invalidate(hoHoursProvider);
    ref.invalidate(hoTopProductsProvider);
    ref.invalidate(hoDayCloseProvider);
    ref.invalidate(hoAlertsProvider);
    ref.invalidate(hoApprovalsProvider);
  }

  void _pick(HoPreset preset) {
    setState(() => _customError = null);
    if (preset == HoPreset.custom) {
      final (from, to) = ref.read(hoPeriodProvider).range(ref.read(hoClockProvider)());
      _from.text = from;
      _to.text = to;
    }
    ref.read(hoPeriodProvider.notifier).state = HoPeriodSel(
      preset,
      customFrom: preset == HoPreset.custom ? _from.text : null,
      customTo: preset == HoPreset.custom ? _to.text : null,
    );
  }

  void _applyCustom() {
    final l = context.moL10n;
    final re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final from = _from.text.trim();
    final to = _to.text.trim();
    if (!re.hasMatch(from) || !re.hasMatch(to)) {
      setState(() => _customError = l.mo_ho_custom_invalid);
      return;
    }
    if (from.compareTo(to) > 0) {
      setState(() => _customError = l.mo_ho_custom_order);
      return;
    }
    setState(() => _customError = null);
    ref.read(hoPeriodProvider.notifier).state = HoPeriodSel(HoPreset.custom, customFrom: from, customTo: to);
  }

  void _toggleOutlet(String id) {
    final current = {...ref.read(hoOutletFilterProvider)};
    if (!current.remove(id)) current.add(id);
    ref.read(hoOutletFilterProvider.notifier).state = current;
  }

  Future<void> _export(HoQuery q) async {
    final l = context.moL10n;
    setState(() => _exporting = true);
    try {
      final file = await ref.read(hoRepositoryProvider).export(
            from: q.$1,
            to: q.$2,
            outletIds: q.$3.isEmpty ? const [] : q.$3.split(','),
          );
      await ref.read(hoExportSaverProvider)(file);
      if (mounted) showAppToast(context, l.mo_ho_export_done(file.filename));
    } catch (e) {
      if (mounted) showAppToast(context, moErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _decide(HoApproval a, String decision, String idsKey) async {
    final l = context.moL10n;
    setState(() => _deciding = a.id);
    try {
      await ref.read(hoRepositoryProvider).decideApproval(a.id, decision: decision);
      ref.invalidate(hoApprovalsProvider);
      ref.invalidate(hoAlertsProvider);
      if (mounted) {
        showAppToast(
          context,
          decision == 'APPROVED' ? l.mo_ho_appr_approved(a.outletName) : l.mo_ho_appr_declined(a.outletName),
        );
      }
    } catch (e) {
      ref.invalidate(hoApprovalsProvider);
      if (mounted) showAppToast(context, moErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _deciding = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final allowed = can(ref, Perm.hoView, AccessLevel.view);
    final canDecide = can(ref, Perm.hoView, AccessLevel.edit);
    final q = hoQueryOf(ref);

    if (!allowed) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.mo_ho_no_access)));
    }

    final ids = q.$3;
    final summary = ref.watch(hoSummaryProvider(q));
    final hours = ref.watch(hoHoursProvider((q.$2, ids)));
    final top = ref.watch(hoTopProductsProvider(q));
    final dayClose = ref.watch(hoDayCloseProvider((q.$2, ids)));
    final alerts = ref.watch(hoAlertsProvider(ids));
    final approvals = ref.watch(hoApprovalsProvider(ids));
    final outlets = ref.watch(hoOutletsProvider);
    final codes = <String, String>{
      for (final o in outlets.valueOrNull ?? const <HoOutletLive>[]) o.id: o.code,
      for (final o in summary.valueOrNull?.outlets ?? const <HoOutletMetrics>[]) o.outletId: o.code,
    };

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= moTableMinWidth;
          return Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: l.mo_ho_title,
                  breadcrumb: l.mo_ho_breadcrumb,
                  actions: [
                    AppButton(
                      key: const ValueKey('mo-ho-refresh'),
                      label: l.mo_ho_refresh,
                      icon: Icons.refresh,
                      onPressed: _refresh,
                    ),
                    AppButton(
                      key: const ValueKey('mo-ho-export'),
                      label: l.mo_ho_export,
                      icon: Icons.download_outlined,
                      loading: _exporting,
                      onPressed: _exporting ? null : () => _export(q),
                    ),
                  ],
                ),
                Expanded(
                  child: ListView(
                    children: [
                      _filters(context, outlets),
                      SizedBox(height: t.spacing.md),
                      _section<HoSummary>(summary, (s) => _kpis(context, s), () => ref.invalidate(hoSummaryProvider)),
                      SizedBox(height: t.spacing.md),
                      _section<HoSummary>(
                        summary,
                        (s) => _outletComparison(context, s, wide),
                        () => ref.invalidate(hoSummaryProvider),
                      ),
                      SizedBox(height: t.spacing.md),
                      _card(
                        context,
                        l.mo_ho_hours_title,
                        _section<HoSalesByHour>(
                          hours,
                          (h) => _hours(context, h),
                          () => ref.invalidate(hoHoursProvider),
                        ),
                      ),
                      SizedBox(height: t.spacing.md),
                      _card(
                        context,
                        l.mo_ho_top_title,
                        _section<List<HoTopProduct>>(
                          top,
                          (rows) => _topProducts(context, rows, codes),
                          () => ref.invalidate(hoTopProductsProvider),
                        ),
                      ),
                      SizedBox(height: t.spacing.md),
                      _card(
                        context,
                        l.mo_ho_dayclose_title,
                        _section<List<HoDayClose>>(
                          dayClose,
                          (rows) => _dayClose(context, rows),
                          () => ref.invalidate(hoDayCloseProvider),
                        ),
                      ),
                      SizedBox(height: t.spacing.md),
                      _card(
                        context,
                        l.mo_ho_alerts_title,
                        _section<List<HoAlert>>(
                          alerts,
                          (rows) => _alerts(context, rows),
                          () => ref.invalidate(hoAlertsProvider),
                        ),
                      ),
                      SizedBox(height: t.spacing.md),
                      _card(
                        context,
                        l.mo_ho_appr_title,
                        _section<List<HoApproval>>(
                          approvals,
                          (rows) => _approvals(context, rows, canDecide, ids),
                          () => ref.invalidate(hoApprovalsProvider),
                        ),
                      ),
                      SizedBox(height: t.spacing.lg),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  /// Loading, error and data states of one section.
  Widget _section<T>(AsyncValue<T> value, Widget Function(T) build, VoidCallback retry) {
    final l = context.moL10n;
    if (value.hasValue) return build(value.requireValue);
    if (value.hasError) {
      return ErrorState(message: moErrorMessage(l, value.error!), onRetry: retry);
    }
    return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
  }

  Widget _card(BuildContext context, String title, Widget child) =>
      AppCard(title: title, child: child);

  // --- filters ---------------------------------------------------------------

  Widget _filters(BuildContext context, AsyncValue<List<HoOutletLive>> outlets) {
    final t = context.tokens;
    final l = context.moL10n;
    final period = ref.watch(hoPeriodProvider);
    final selected = ref.watch(hoOutletFilterProvider);
    final labels = <HoPreset, String>{
      HoPreset.today: l.mo_ho_period_today,
      HoPreset.yesterday: l.mo_ho_period_yesterday,
      HoPreset.week: l.mo_ho_period_week,
      HoPreset.month: l.mo_ho_period_month,
      HoPreset.custom: l.mo_ho_period_custom,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final e in labels.entries)
              PosChoiceChip(
                key: ValueKey('mo-ho-period-${e.key.name}'),
                label: e.value,
                selected: period.preset == e.key,
                onTap: () => _pick(e.key),
              ),
          ],
        ),
        if (period.preset == HoPreset.custom) ...[
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 170,
                child: AppTextField(
                  key: const ValueKey('mo-ho-from'),
                  label: l.mo_ho_custom_from,
                  controller: _from,
                  hint: 'YYYY-MM-DD',
                ),
              ),
              SizedBox(
                width: 170,
                child: AppTextField(
                  key: const ValueKey('mo-ho-to'),
                  label: l.mo_ho_custom_to,
                  controller: _to,
                  hint: 'YYYY-MM-DD',
                ),
              ),
              AppButton(
                key: const ValueKey('mo-ho-custom-apply'),
                label: l.mo_ho_custom_apply,
                variant: AppButtonVariant.primary,
                onPressed: _applyCustom,
              ),
            ],
          ),
          if (_customError != null) ...[
            SizedBox(height: t.spacing.xs),
            InlineAlert(message: _customError!),
          ],
        ],
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            PosChoiceChip(
              key: const ValueKey('mo-ho-outlet-all'),
              label: l.mo_ho_outlets_all,
              selected: selected.isEmpty,
              onTap: () => ref.read(hoOutletFilterProvider.notifier).state = const {},
            ),
            for (final o in outlets.valueOrNull ?? const <HoOutletLive>[])
              PosChoiceChip(
                key: ValueKey('mo-ho-outlet-${o.id}'),
                label: o.name,
                selected: selected.contains(o.id),
                onTap: () => _toggleOutlet(o.id),
              ),
          ],
        ),
      ],
    );
  }

  // --- KPI tiles -------------------------------------------------------------

  Widget _kpis(BuildContext context, HoSummary s) {
    final t = context.tokens;
    final l = context.moL10n;
    final m = s.totals;
    return Wrap(
      spacing: t.spacing.md,
      runSpacing: t.spacing.md,
      children: [
        _Kpi(
          tileKey: 'mo-ho-kpi-net',
          label: l.mo_ho_kpi_net,
          value: moMoney(m.netSales),
          change: m.changePercent,
          changeLabel: l.mo_ho_kpi_vs_prev,
        ),
        _Kpi(tileKey: 'mo-ho-kpi-orders', label: l.mo_ho_kpi_orders, value: '${m.orders}'),
        _Kpi(tileKey: 'mo-ho-kpi-covers', label: l.mo_ho_kpi_covers, value: '${m.covers}'),
        _Kpi(tileKey: 'mo-ho-kpi-percover', label: l.mo_ho_kpi_per_cover, value: moMoney(m.perCover)),
        _Kpi(
          tileKey: 'mo-ho-kpi-voids',
          label: l.mo_ho_kpi_voids,
          value: '${m.voidCount}',
          sub: moMoney(m.voidAmount),
        ),
        _Kpi(
          tileKey: 'mo-ho-kpi-labour',
          label: l.mo_ho_kpi_labour,
          value: m.labourPercent == null ? '—' : '${m.labourPercent}%',
        ),
      ],
    );
  }

  // --- outlet comparison -------------------------------------------------------

  Widget _outletComparison(BuildContext context, HoSummary s, bool wide) {
    final t = context.tokens;
    final l = context.moL10n;
    if (s.outlets.isEmpty) {
      return AppCard(title: l.mo_ho_table_title, child: EmptyState(title: l.mo_ho_table_empty));
    }
    if (!wide) {
      return AppCard(
        title: l.mo_ho_table_title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in s.outlets) ...[
              _OutletCard(key: ValueKey('mo-ho-card-${o.outletId}'), row: o),
              SizedBox(height: t.spacing.sm),
            ],
          ],
        ),
      );
    }
    return AppCard(
      title: l.mo_ho_table_title,
      child: AppDataTable<HoOutletMetrics>(
        rows: s.outlets,
        columns: [
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_outlet,
            cell: (o) => _OutletName(row: o),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_net,
            numeric: true,
            cell: (o) => Text(moMoney(o.metrics.netSales), key: ValueKey('mo-ho-net-${o.outletId}')),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_change,
            numeric: true,
            cell: (o) => _ChangeText(percent: o.metrics.changePercent, key: ValueKey('mo-ho-change-${o.outletId}')),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_orders,
            numeric: true,
            cell: (o) => Text('${o.metrics.orders}'),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_covers,
            numeric: true,
            cell: (o) => Text('${o.metrics.covers}'),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_per_cover,
            numeric: true,
            cell: (o) => Text(moMoney(o.metrics.perCover)),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_voids,
            numeric: true,
            cell: (o) => Text('${o.metrics.voidCount}'),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_split,
            cell: (o) => Text(_split(l, o.metrics)),
          ),
          AppColumn<HoOutletMetrics>(
            label: l.mo_ho_col_labour,
            numeric: true,
            cell: (o) => Text(o.metrics.labourPercent == null ? '—' : '${o.metrics.labourPercent}%'),
          ),
        ],
      ),
    );
  }

  // --- sales by hour -----------------------------------------------------------

  Widget _hours(BuildContext context, HoSalesByHour h) {
    final t = context.tokens;
    final l = context.moL10n;
    if (h.series.isEmpty) return EmptyState(title: l.mo_ho_hours_empty);
    var maxV = 0.0;
    for (final s in h.series) {
      for (final v in s.numbers) {
        if (v > maxV) maxV = v;
      }
    }
    final palette = <Color>[
      t.color.background.accent,
      context.ext.statusGreen,
      context.ext.statusAmber,
      context.ext.statusBlue,
      context.ext.statusRed,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < h.series.length; i++) ...[
          _HourRow(
            key: ValueKey('mo-ho-hours-${h.series[i].outletId}'),
            series: h.series[i],
            maxValue: maxV,
            color: palette[i % palette.length],
          ),
          SizedBox(height: t.spacing.sm),
        ],
        Row(
          children: [
            SizedBox(width: _HourRow.labelWidth + t.spacing.sm),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final hh in const [0, 6, 12, 18, 23])
                    Text('$hh', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: t.color.content.muted)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- top products ------------------------------------------------------------

  Widget _topProducts(BuildContext context, List<HoTopProduct> rows, Map<String, String> codes) {
    final t = context.tokens;
    final l = context.moL10n;
    if (rows.isEmpty) return EmptyState(title: l.mo_ho_top_empty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in rows)
          Container(
            key: ValueKey('mo-ho-top-${p.productId}'),
            padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.color.border.subtle))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        p.categoryName == null ? p.name : '${p.name} · ${p.categoryName}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(l.mo_ho_top_qty_revenue(_qty(p.qty), moMoney(p.revenue))),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Wrap(
                  spacing: t.spacing.xs,
                  runSpacing: t.spacing.xs,
                  children: [
                    for (final o in p.byOutlet)
                      StatusBadge(
                        key: ValueKey('mo-ho-top-${p.productId}-${o.outletId}'),
                        label: '${codes[o.outletId] ?? o.outletId} ${_qty(o.qty)}',
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // --- day close ---------------------------------------------------------------

  Widget _dayClose(BuildContext context, List<HoDayClose> rows) {
    final t = context.tokens;
    final l = context.moL10n;
    if (rows.isEmpty) return EmptyState(title: l.mo_ho_dayclose_empty);
    return Wrap(
      spacing: t.spacing.md,
      runSpacing: t.spacing.sm,
      children: [
        for (final d in rows)
          Container(
            key: ValueKey('mo-ho-dayclose-${d.outletId}'),
            padding: EdgeInsets.all(t.spacing.sm),
            decoration: BoxDecoration(
              border: Border.all(color: t.color.border.subtle),
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(d.name, style: Theme.of(context).textTheme.titleSmall),
                SizedBox(height: t.spacing.xs),
                StatusBadge(label: _dayLabel(l, d.status), tone: _dayTone(d.status)),
                if (d.cashVariance != null) ...[
                  SizedBox(height: t.spacing.xs),
                  Text(
                    l.mo_ho_dayclose_variance(moMoney(d.cashVariance)),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // --- alerts ------------------------------------------------------------------

  Widget _alerts(BuildContext context, List<HoAlert> rows) {
    final t = context.tokens;
    final l = context.moL10n;
    if (rows.isEmpty) return EmptyState(title: l.mo_ho_alerts_empty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++)
          Padding(
            key: ValueKey('mo-ho-alert-$i'),
            padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
            child: Row(
              children: [
                Icon(_alertIcon(rows[i].kind), size: 18, color: context.ext.statusAmber),
                SizedBox(width: t.spacing.sm),
                Expanded(child: Text('${rows[i].outletName}: ${rows[i].text}')),
              ],
            ),
          ),
      ],
    );
  }

  // --- approvals ---------------------------------------------------------------

  Widget _approvals(BuildContext context, List<HoApproval> rows, bool canDecide, String idsKey) {
    final t = context.tokens;
    final l = context.moL10n;
    if (rows.isEmpty) return EmptyState(key: const ValueKey('mo-ho-appr-empty'), title: l.mo_ho_appr_empty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in rows)
          Container(
            key: ValueKey('mo-ho-appr-${a.id}'),
            margin: EdgeInsets.only(bottom: t.spacing.sm),
            padding: EdgeInsets.all(t.spacing.sm),
            decoration: BoxDecoration(
              border: Border.all(color: t.color.border.subtle),
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(label: a.outletName, tone: StatusTone.info),
                    StatusBadge(label: _approvalType(l, a.type), tone: StatusTone.warning),
                    if (a.amount != null && a.type != 'DISCOUNT') Text(moMoney(a.amount)),
                    if (a.amount != null && a.type == 'DISCOUNT') Text('${a.amount}%'),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(a.reason),
                if (a.requestedByName != null)
                  Text(
                    l.mo_ho_appr_requested_by(a.requestedByName!),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary),
                  ),
                SizedBox(height: t.spacing.sm),
                if (canDecide)
                  Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.xs,
                    children: [
                      AppButton(
                        key: ValueKey('mo-ho-approve-${a.id}'),
                        label: l.mo_ho_appr_approve,
                        variant: AppButtonVariant.primary,
                        loading: _deciding == a.id,
                        onPressed: _deciding != null ? null : () => _decide(a, 'APPROVED', idsKey),
                      ),
                      AppButton(
                        key: ValueKey('mo-ho-decline-${a.id}'),
                        label: l.mo_ho_appr_decline,
                        variant: AppButtonVariant.danger,
                        onPressed: _deciding != null ? null : () => _decide(a, 'DECLINED', idsKey),
                      ),
                    ],
                  )
                else
                  Text(
                    l.mo_ho_appr_view_only,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.muted),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// --- small pieces ----------------------------------------------------------------

String _qty(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String _split(AppLocalizations l, HoMetrics m) {
  final net = double.tryParse(m.netSales) ?? 0;
  if (net <= 0) return '—';
  int pct(String v) => ((double.tryParse(v) ?? 0) / net * 100).round();
  return l.mo_ho_split_value(pct(m.foodSales), pct(m.liquorSales));
}

String _dayLabel(AppLocalizations l, String status) => switch (status) {
      'LOCKED' => l.mo_ho_day_locked,
      'OPEN' => l.mo_ho_day_open,
      _ => l.mo_ho_day_not_started,
    };

StatusTone _dayTone(String status) => switch (status) {
      'LOCKED' => StatusTone.success,
      'OPEN' => StatusTone.info,
      _ => StatusTone.neutral,
    };

IconData _alertIcon(String kind) => switch (kind) {
      'STOCK' => Icons.inventory_2_outlined,
      'DEVICE' => Icons.print_disabled_outlined,
      'APPROVAL' => Icons.rule_outlined,
      'INDENT' => Icons.local_shipping_outlined,
      _ => Icons.event_busy_outlined,
    };

String _approvalType(AppLocalizations l, String type) => switch (type) {
      'VOID' => l.mo_ho_appr_type_void,
      'DISCOUNT' => l.mo_ho_appr_type_discount,
      'REFUND' => l.mo_ho_appr_type_refund,
      'NO_SALE' => l.mo_ho_appr_type_no_sale,
      _ => type,
    };

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.tileKey,
    required this.label,
    required this.value,
    this.change,
    this.changeLabel,
    this.sub,
  });

  final String tileKey;
  final String label;
  final String value;
  final String? change;
  final String? changeLabel;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 210,
      child: AppCard(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
              SizedBox(height: t.spacing.xs),
              Text(value, key: ValueKey(tileKey), style: text.headlineSmall),
              if (changeLabel != null) ...[
                SizedBox(height: t.spacing.xs),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ChangeText(percent: change, key: ValueKey('$tileKey-change')),
                    SizedBox(width: t.spacing.xs),
                    Flexible(
                      child: Text(changeLabel!, style: text.bodySmall?.copyWith(color: t.color.content.muted)),
                    ),
                  ],
                ),
              ],
              if (sub != null) ...[
                SizedBox(height: t.spacing.xs),
                Text(sub!, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
              ],
            ],
          ),
        ),
    );
  }
}

/// The change vs the previous period: green up, red down, a dash when unknown.
class _ChangeText extends StatelessWidget {
  const _ChangeText({super.key, required this.percent});

  final String? percent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = percent == null ? null : double.tryParse(percent!);
    final color = v == null || v == 0
        ? t.color.content.secondary
        : (v > 0 ? context.ext.statusGreen : t.color.content.danger);
    return Text(moChange(percent), style: TextStyle(color: color, fontWeight: FontWeight.w600));
  }
}

class _OutletName extends StatelessWidget {
  const _OutletName({required this.row});

  final HoOutletMetrics row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(row.name, style: Theme.of(context).textTheme.titleSmall),
        if (row.ownership == OutletOwnership.franchise) StatusBadge(label: l.mo_outlet_franchise, tone: StatusTone.warning),
        if (row.kind == OutletKind.centralKitchen) StatusBadge(label: l.mo_outlet_kind_ck, tone: StatusTone.info),
      ],
    );
  }
}

/// One outlet as a card (below 1000 px).
class _OutletCard extends StatelessWidget {
  const _OutletCard({super.key, required this.row});

  final HoOutletMetrics row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final m = row.metrics;
    final text = Theme.of(context).textTheme;
    Widget stat(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: text.labelSmall?.copyWith(color: t.color.content.secondary)),
            Text(value, style: text.titleSmall),
          ],
        );
    return Container(
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        border: Border.all(color: t.color.border.subtle),
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _OutletName(row: row)),
              _ChangeText(percent: m.changePercent),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(moMoney(m.netSales), key: ValueKey('mo-ho-net-${row.outletId}'), style: text.headlineSmall),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.lg,
            runSpacing: t.spacing.sm,
            children: [
              stat(l.mo_ho_col_orders, '${m.orders}'),
              stat(l.mo_ho_col_covers, '${m.covers}'),
              stat(l.mo_ho_col_per_cover, moMoney(m.perCover)),
              stat(l.mo_ho_col_voids, '${m.voidCount}'),
              stat(l.mo_ho_col_split, _split(l, m)),
              stat(l.mo_ho_col_labour, m.labourPercent == null ? '—' : '${m.labourPercent}%'),
            ],
          ),
        ],
      ),
    );
  }
}

/// One outlet's sales by hour as 24 bars on a shared scale.
class _HourRow extends StatelessWidget {
  const _HourRow({super.key, required this.series, required this.maxValue, required this.color});

  final HoHourSeries series;
  final double maxValue;
  final Color color;

  static const labelWidth = 110.0;
  static const barArea = 44.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final values = series.numbers;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(series.name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ),
        SizedBox(width: t.spacing.sm),
        Expanded(
          child: SizedBox(
            height: barArea,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var h = 0; h < 24; h++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: FractionallySizedBox(
                        alignment: Alignment.bottomCenter,
                        heightFactor: maxValue <= 0 || h >= values.length
                            ? 0.02
                            : (values[h] / maxValue).clamp(0.02, 1.0).toDouble(),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
