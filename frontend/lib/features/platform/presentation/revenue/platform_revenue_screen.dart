import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';
import 'record_payment_dialog.dart';

/// `/platform/revenue`: KPI tiles, MRR by month, feature use, pass-through costs against add-on revenue, and
/// the SaaS invoices with Record payment and PDF.
class PlatformRevenueScreen extends ConsumerWidget {
  const PlatformRevenueScreen({super.key});

  String _service(AppLocalizations l, String s) {
    switch (s) {
      case 'WHATSAPP':
        return l.plt_svc_whatsapp;
      case 'AI':
        return l.plt_svc_ai;
    }
    return l.plt_svc_sms;
  }

  /// Signed change text such as "+6.2%".
  String _signed(num v) => '${v >= 0 ? '+' : ''}${pltPct(v)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.pltL10n;
    final t = context.tokens;
    final async = ref.watch(platformRevenueProvider);
    final m = async.valueOrNull;
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        Text(l.plt_revenue_title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: t.color.content.primary)),
        SizedBox(height: t.spacing.md),
        if (m == null)
          AppCard(
            child: async.hasError
                ? ErrorState(message: pltErrorMessage(l, async.error!), onRetry: () => ref.invalidate(platformRevenueProvider))
                : const PltLoading(),
          )
        else ...[
          _kpis(l, t, m),
          SizedBox(height: t.spacing.md),
          _charts(l, t, m),
          SizedBox(height: t.spacing.md),
          _passThrough(l, t, m),
        ],
        SizedBox(height: t.spacing.md),
        const _InvoicesCard(),
      ],
    );
  }

  Widget _kpis(AppLocalizations l, ThemeTokens t, RevenueMetrics m) {
    Widget tile(String key, String label, String value, String caption) => SizedBox(
          width: 200,
          child: AppCard(child: PltStatTile(label: label, value: value, caption: caption, valueKey: ValueKey('plt-kpi-$key'))),
        );
    return Wrap(
      key: const ValueKey('plt-kpis'),
      spacing: t.spacing.md,
      runSpacing: t.spacing.md,
      children: [
        tile('mrr', l.plt_kpi_mrr, pltMoney(m.mrr), l.plt_kpi_mrr_change(_signed(m.mrrChangePct))),
        tile('paying', l.plt_kpi_paying, pltCount(m.paying), l.plt_kpi_paying_delta(m.payingDelta >= 0 ? '+${m.payingDelta}' : '${m.payingDelta}')),
        tile('trials', l.plt_kpi_trials, pltCount(m.trials), l.plt_kpi_trials_convert(pltPct(m.trialConversionPct))),
        tile('churn', l.plt_kpi_churn, pltPct(m.churnPct), l.plt_kpi_churn_count(m.churnedThisMonth)),
        tile('outlets', l.plt_kpi_outlets, pltCount(m.outletsLive), l.plt_kpi_outlets_per(m.outletsPerTenant.toStringAsFixed(1))),
      ],
    );
  }

  Widget _charts(AppLocalizations l, ThemeTokens t, RevenueMetrics m) {
    final maxMrr = m.mrrByMonth.fold<num>(0, (a, p) => p.mrr > a ? p.mrr : a);
    final bars = AppCard(
      key: const ValueKey('plt-mrr-chart'),
      title: l.plt_mrr_by_month,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 200,
            child: Semantics(
              label: l.plt_mrr_chart_label,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final p in m.mrrByMonth)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Tooltip(
                          message: '${p.month} · ${pltMoney(p.mrr)}',
                          child: FractionallySizedBox(
                            heightFactor: maxMrr == 0 ? 0.02 : (p.mrr / maxMrr).clamp(0.02, 1.0).toDouble(),
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              decoration: BoxDecoration(
                                color: t.color.background.accent,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: t.spacing.sm),
          if (m.mrrByMonth.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [PltMuted(m.mrrByMonth.first.month), PltMuted(m.mrrByMonth.last.month)],
            ),
        ],
      ),
    );
    final use = AppCard(
      key: const ValueKey('plt-feature-use'),
      title: l.plt_feature_use,
      child: Column(
        children: [
          for (final f in m.featureUse)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(width: 150, child: Text(f.name)),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (f.sharePct / 100).clamp(0.0, 1.0).toDouble(),
                        minHeight: 10,
                        backgroundColor: t.color.border.subtle,
                        color: t.color.background.accent,
                      ),
                    ),
                  ),
                  SizedBox(width: 56, child: Text(pltPct(f.sharePct), textAlign: TextAlign.end)),
                ],
              ),
            ),
        ],
      ),
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= pltWideBreakpoint) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: bars),
            SizedBox(width: t.spacing.md),
            Expanded(flex: 2, child: use),
          ],
        );
      }
      return Column(children: [bars, SizedBox(height: t.spacing.md), use]);
    });
  }

  Widget _passThrough(AppLocalizations l, ThemeTokens t, RevenueMetrics m) {
    TextStyle head = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.color.content.secondary);
    Widget cell(Widget child, int flex) => Expanded(flex: flex, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4), child: child));
    return AppCard(
      key: const ValueKey('plt-pass-through'),
      title: l.plt_pass_through,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: 640,
          child: Column(
            children: [
              Row(children: [
                cell(Text(l.plt_pt_service, style: head), 3),
                cell(Text(l.plt_pt_volume, style: head), 2),
                cell(Text(l.plt_pt_cost, style: head), 2),
                cell(Text(l.plt_pt_billed, style: head), 2),
                cell(Text(l.plt_pt_margin, style: head), 2),
              ]),
              const Divider(height: 1),
              for (final p in m.passThrough)
                Row(
                  key: ValueKey('plt-pt-${p.service}'),
                  children: [
                    cell(Text(_service(l, p.service)), 3),
                    cell(Text(pltCount(p.volume)), 2),
                    cell(Text(pltMoney(p.cost)), 2),
                    cell(Text(pltMoney(p.billed)), 2),
                    cell(Text(pltMoney(p.margin)), 2),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvoicesCard extends ConsumerWidget {
  const _InvoicesCard();

  Future<void> _pay(BuildContext context, WidgetRef ref, PlatformInvoice inv) async {
    final l = context.pltL10n;
    final done = await showRecordPaymentDialog(context, inv);
    if (done != true) return;
    ref.invalidate(platformInvoicesProvider);
    if (context.mounted) showAppToast(context, l.plt_toast_payment_recorded(inv.number));
  }

  Future<void> _pdf(BuildContext context, WidgetRef ref, PlatformInvoice inv) async {
    final l = context.pltL10n;
    try {
      final file = await ref.read(platformRevenueRepositoryProvider).invoicePdf(inv.id);
      if (context.mounted) showAppToast(context, l.plt_toast_pdf(file.filename));
    } catch (e) {
      if (context.mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.pltL10n;
    final t = context.tokens;
    final async = ref.watch(platformInvoicesProvider);
    final filter = ref.watch(invoiceStatusFilterProvider);
    final isSuper = ref.watch(platformSessionProvider).isSuperAdmin;
    final invoices = async.valueOrNull;
    final statuses = [
      InvoiceStatuses.issued,
      InvoiceStatuses.overdue,
      InvoiceStatuses.paid,
      InvoiceStatuses.voided,
    ];
    Widget body;
    if (invoices == null) {
      body = async.hasError
          ? ErrorState(message: pltErrorMessage(l, async.error!), onRetry: () => ref.invalidate(platformInvoicesProvider))
          : const PltLoading();
    } else if (invoices.isEmpty) {
      body = EmptyState(key: const ValueKey('plt-invoices-empty'), title: l.plt_invoices_empty, icon: Icons.receipt_long_outlined);
    } else {
      body = Column(
        children: [
          for (final inv in invoices)
            Padding(
              key: ValueKey('plt-invoice-${inv.id}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(width: 190, child: Text(inv.number, style: const TextStyle(fontWeight: FontWeight.w600))),
                  SizedBox(width: 140, child: Text(inv.tenantName)),
                  SizedBox(width: 100, child: Text(pltMoney(inv.total))),
                  SizedBox(width: 130, child: PltMuted(l.plt_inv_due(pltDate(inv.dueAt)))),
                  StatusBadge(label: pltInvoiceStatusLabel(l, inv.status), tone: pltInvoiceTone(inv.status)),
                  if (isSuper && inv.isPayable)
                    AppButton(
                      key: ValueKey('plt-record-payment-${inv.id}'),
                      label: l.plt_record_payment,
                      onPressed: () => _pay(context, ref, inv),
                    ),
                  AppButton(
                    key: ValueKey('plt-invoice-pdf-${inv.id}'),
                    label: l.plt_pdf,
                    icon: Icons.picture_as_pdf_outlined,
                    onPressed: () => _pdf(context, ref, inv),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return AppCard(
      key: const ValueKey('plt-invoices'),
      title: l.plt_invoices_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 220,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 220,
                child: AppSelect<String>(
                  key: const ValueKey('plt-invoice-filter'),
                  label: l.plt_filter_status,
                  value: filter,
                  items: [
                    AppSelectItem('', l.plt_filter_all_statuses),
                    for (final s in statuses) AppSelectItem(s, pltInvoiceStatusLabel(l, s)),
                  ],
                  onChanged: (v) => ref.read(invoiceStatusFilterProvider.notifier).state = v ?? '',
                ),
              ),
            ),
          ),
          SizedBox(height: t.spacing.sm),
          body,
        ],
      ),
    );
  }
}
