import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/ui.dart';
import 'dashboard_overview.dart';
import '../../accounting/data/accounting_models.dart' show dateToWire;
import '../../ho/data/ho_models.dart';
import '../../ho/data/ho_providers.dart';
import '../../ho/presentation/mo_l10n.dart';

/// Phase 9 (M-E): true while the owner dashboard's "All" chip is selected.
final dashboardAllProvider = StateProvider.autoDispose<bool>((ref) => false);

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(dashboardAllProvider);
    return Scaffold(
      backgroundColor: context.tokens.color.background.canvas,
      // Dec 2026: the section title is in the top bar; the period bar opens the page.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // phase 9 M-E: outlet chips (Main · Rooftop · All).
          const _OutletChips(),
          Expanded(child: all ? const _AllOutletsPanel() : const DashboardOverview()),
        ],
      ),
    );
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
    // Same side margin as the overview below (sm on a phone, md wider) and a
    // gap above, so the bar doesn't touch the page tabs.
    return LayoutBuilder(builder: (context, c) {
      final pad = c.maxWidth < DashTokens.phoneBreakpoint ? t.spacing.sm : t.spacing.md;
      return Padding(
        padding: EdgeInsets.fromLTRB(pad, t.spacing.sm, pad, 0),
        child: AppSegmentedBar(
          key: const ValueKey('mo-dash-chips'),
          // Long outlet names on a phone: a dropdown instead of a clipped bar.
          overflowSelectLabel: l.mo_switch_outlet,
          segments: [
            for (final o in outlets)
              AppSegment(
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
              AppSegment(
                key: const ValueKey('mo-dash-chip-all'),
                label: l.mo_dash_all,
                selected: all,
                onTap: () => ref.read(dashboardAllProvider.notifier).state = true,
              ),
          ],
        ),
      );
    });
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
