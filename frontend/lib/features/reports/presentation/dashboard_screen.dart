import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/token_ext.dart';
import '../../../core/ui/ui.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire;
import '../../ai/presentation/insights_cards.dart';
import '../../ho/data/ho_models.dart';
import '../../ho/data/ho_providers.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../online/presentation/channels_report_card.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;

/// Phase 9 (M-E): true while the owner dashboard's "All" chip is selected.
final dashboardAllProvider = StateProvider.autoDispose<bool>((ref) => false);

/// The single-outlet dashboard data. Public so tests can override it.
final dashboardDataProvider = FutureProvider<Map>((ref) async {
  final dio = ref.watch(dioProvider);
  final results = await Future.wait([
    dio.get('/reports/dashboard'),
    dio.get('/reports/top-products', queryParameters: {'limit': 5}),
    dio.get('/reports/recent-orders', queryParameters: {'limit': 5}),
  ]);
  return {
    'summary': results[0].data,
    'top': (results[1].data as List).cast<Map>(),
    'recent': (results[2].data as List).cast<Map>(),
  };
});

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(dashboardAllProvider);
    final data = all ? null : ref.watch(dashboardDataProvider);
    return Scaffold(
      backgroundColor: context.tokens.color.background.canvas,
      // Page header in the body (28/700 Manrope); dark mode lives in the shell's top bar.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.tokens.spacing.lg,
              context.tokens.spacing.lg,
              context.tokens.spacing.lg,
              0,
            ),
            child: PageHeader(
              title: 'Dashboard',
              breadcrumb: 'Overview',
              actions: [
                AppButton(
                  label: 'Refresh',
                  icon: Icons.refresh,
                  onPressed: () {
                    ref.invalidate(dashboardDataProvider);
                    ref.invalidate(hoTodayProvider);
                  },
                ),
              ],
            ),
          ),
          // phase 9 M-E: outlet chips (Main · Rooftop · All).
          const _OutletChips(),
          Expanded(child: all ? const _AllOutletsPanel() : _body(context, data!)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AsyncValue<Map> data) {
    return data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (d) {
          final s = d['summary'] as Map;
          final today = s['today'] as Map;
          final monthly = s['monthly'] as Map;
          final top = d['top'] as List;
          final recent = d['recent'] as List;
          final t = context.tokens;
          final ext = context.ext;
          final text = Theme.of(context).textTheme;
          final labelStyle = text.labelSmall?.copyWith(color: t.color.content.secondary);
          return ListView(
            padding: EdgeInsets.all(t.spacing.lg),
            children: [
              _panel(
                context,
                child: LayoutBuilder(builder: (context, c) {
                  final hero = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Today Revenue', style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                    SizedBox(height: t.spacing.xs),
                    Text(
                      '₹${today['revenue']}',
                      style: AppFonts.apply(
                        t.typography.displayFamily,
                        TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: t.color.content.primary,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                  ]);
                  final others = [
                    _metric(context, 'Today Orders', '${today['ordersCount']}'),
                    _metric(context, 'Today Tax', '₹${today['taxCollected']}'),
                    _metric(context, 'Month Revenue', '₹${monthly['revenue']}'),
                    _metric(context, 'Month Tax', '₹${monthly['taxCollected']}'),
                  ];
                  if (c.maxWidth < 720) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      hero,
                      SizedBox(height: t.spacing.md),
                      Wrap(spacing: t.spacing.lg, runSpacing: t.spacing.md, children: others),
                    ]);
                  }
                  return IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: 2, child: hero),
                      for (final m in others) ...[
                        VerticalDivider(width: t.spacing.lg * 2, color: t.color.border.subtle),
                        Expanded(child: m),
                      ],
                    ]),
                  );
                }),
              ),
              SizedBox(height: t.spacing.lg),
              _panel(
                context,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Top Selling Products', style: text.titleMedium),
                  SizedBox(height: t.spacing.sm),
                  Container(
                    color: ext.subtleFill,
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
                    child: Row(children: [
                      Expanded(child: Text('Product', style: labelStyle)),
                      Text('Sold · Revenue', style: labelStyle),
                    ]),
                  ),
                  ...top.map((p) => _row(
                        context,
                        Row(children: [
                          Expanded(child: Text(p['productName'] as String)),
                          Text('${p['quantitySold']} sold · ₹${p['revenue']}'),
                        ]),
                      )),
                ]),
              ),
              SizedBox(height: t.spacing.lg),
              _panel(
                context,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Recent Orders', style: text.titleMedium),
                  SizedBox(height: t.spacing.sm),
                  ...recent.map((o) => _row(
                        context,
                        Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text((o['invoiceNumber'] ?? o['orderNumber'] ?? '—') as String),
                              Text(o['status'] as String,
                                  style: text.bodySmall?.copyWith(color: t.color.content.muted)),
                            ]),
                          ),
                          Text('₹${o['grandTotal']}'),
                        ]),
                      )),
                ]),
              ),
              // phase 11 S-H: yesterday at a glance and the 7-day forecast (hidden without ai.use).
              const AiInsightsCards(),
              // phase 10 N-F: channel sales (hidden without online.orders).
              SizedBox(height: t.spacing.lg),
              const ChannelsReportCard(),
            ],
          );
        },
      );
  }

  Widget _row(BuildContext context, Widget child) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.subtle)),
      ),
      child: child,
    );
  }

  Widget _panel(BuildContext context, {required Widget child}) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.all(t.spacing.lg),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: t.color.border.standard),
        boxShadow: context.ext.cardShadow,
      ),
      child: child,
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final t = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary)),
      SizedBox(height: t.spacing.xs),
      Text(
        value,
        overflow: TextOverflow.ellipsis,
        style: AppFonts.apply(
          t.typography.displayFamily,
          TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: t.color.content.primary,
            fontFeatures: kTabularFigures,
          ),
        ),
      ),
    ]);
  }
}


/// Chips for each outlet the person works at plus "All" (needs `ho.view`).
/// Hidden when there is only one outlet. A chip for another outlet switches to
/// it, like the header switcher; "All" shows today's consolidated figures.
class _OutletChips extends ConsumerWidget {
  const _OutletChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).session;
    final outlets = session?.outlets ?? const <OutletAccess>[];
    final canAll = can(ref, Perm.hoView, AccessLevel.view);
    if (outlets.length < 2 && !(canAll && outlets.isNotEmpty)) return const SizedBox.shrink();
    final t = context.tokens;
    final l = context.moL10n;
    final all = ref.watch(dashboardAllProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.lg, 0, t.spacing.lg, t.spacing.sm),
      child: Wrap(
        key: const ValueKey('mo-dash-chips'),
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        children: [
          for (final o in outlets)
            PosChoiceChip(
              key: ValueKey('mo-dash-chip-${o.id}'),
              label: o.name,
              selected: !all && o.id == session?.outlet.id,
              onTap: () async {
                ref.read(dashboardAllProvider.notifier).state = false;
                if (o.id == session?.outlet.id) return;
                final ok = await ref.read(sessionProvider.notifier).switchOutlet(o.id);
                if (!context.mounted) return;
                showAppToast(
                  context,
                  ok ? l.mo_switch_done : (ref.read(sessionProvider).error ?? l.mo_switch_failed),
                );
              },
            ),
          if (canAll)
            PosChoiceChip(
              key: const ValueKey('mo-dash-chip-all'),
              label: l.mo_dash_all,
              selected: all,
              onTap: () => ref.read(dashboardAllProvider.notifier).state = true,
            ),
        ],
      ),
    );
  }
}

/// Today's consolidated figures for every outlet (`GET /ho/summary`).
class _AllOutletsPanel extends ConsumerWidget {
  const _AllOutletsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.moL10n;
    final now = ref.watch(hoClockProvider)();
    final today = dateToWire(DateTime(now.year, now.month, now.day));
    final summary = ref.watch(hoTodayProvider(today));
    final approvals = ref.watch(hoApprovalsProvider(''));
    final text = Theme.of(context).textTheme;

    if (summary.hasError && !summary.hasValue) {
      return ErrorState(
        message: moErrorMessage(l, summary.error!),
        onRetry: () => ref.invalidate(hoTodayProvider),
      );
    }
    if (!summary.hasValue) return const Center(child: CircularProgressIndicator());
    final s = summary.requireValue;
    final m = s.totals;
    final pending = approvals.valueOrNull?.length ?? 0;

    return ListView(
      key: const ValueKey('mo-dash-all-panel'),
      padding: EdgeInsets.all(t.spacing.lg),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.mo_dash_all_today, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
              SizedBox(height: t.spacing.xs),
              Text(moMoney(m.netSales), key: const ValueKey('mo-dash-all-net'), style: text.headlineMedium),
              SizedBox(height: t.spacing.xs),
              Text(
                l.mo_dash_all_line(m.orders, m.covers, moChange(m.changePercent)),
                key: const ValueKey('mo-dash-all-line'),
                style: text.bodyMedium,
              ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.md),
        for (final o in s.outlets) _AllOutletRow(row: o),
        if (pending > 0) ...[
          SizedBox(height: t.spacing.md),
          AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(l.mo_dash_all_approvals(pending), key: const ValueKey('mo-dash-all-approvals')),
                ),
                AppButton(
                  key: const ValueKey('mo-dash-open-ho'),
                  label: l.mo_dash_open_ho,
                  onPressed: () => context.go('/ho'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AllOutletRow extends StatelessWidget {
  const _AllOutletRow({required this.row});

  final HoOutletMetrics row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Container(
      key: ValueKey('mo-dash-all-row-${row.outletId}'),
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.standard),
      ),
      child: Row(
        children: [
          Expanded(child: Text(row.name, style: text.titleSmall)),
          Text(moMoney(row.metrics.netSales), style: text.titleSmall),
          SizedBox(width: t.spacing.sm),
          Text(moChange(row.metrics.changePercent), style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
        ],
      ),
    );
  }
}
