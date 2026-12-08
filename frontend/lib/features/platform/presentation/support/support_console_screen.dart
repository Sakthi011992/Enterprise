import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/theme_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';
import 'live_log_tail.dart';
import 'session_request_dialog.dart';

/// `/platform/support`: tenant health list with P1/P3 tickets, the ticket queue, the selected tenant's panel
/// (plan, app version, access level, error rate, failed payments, devices, sync backlog), the live log tail and
/// Request live session.
class SupportConsoleScreen extends ConsumerStatefulWidget {
  const SupportConsoleScreen({super.key});

  @override
  ConsumerState<SupportConsoleScreen> createState() => _SupportConsoleScreenState();
}

class _SupportConsoleScreenState extends ConsumerState<SupportConsoleScreen> {
  String? _selectedId;
  String _query = '';

  Future<void> _request(SupportTenantPanel panel) async {
    final l = context.pltL10n;
    final request = await showSessionRequestDialog(context, tenantId: panel.id, tenantName: panel.name);
    if (request == null || !mounted) return;
    try {
      final id = await ref.read(platformSupportRepositoryProvider).requestSession(request);
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go('/platform/support/sessions/$id');
      } else {
        showAppToast(context, l.plt_toast_session_requested);
      }
    } catch (e) {
      if (mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final overview = ref.watch(supportOverviewProvider);
    final data = overview.valueOrNull;
    final tickets = ref.watch(supportTicketsProvider).valueOrNull ?? const <SupportTicketItem>[];
    if (data == null) {
      return ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          overview.hasError
              ? ErrorState(message: pltErrorMessage(l, overview.error!), onRetry: () => ref.invalidate(supportOverviewProvider))
              : const PltLoading(),
        ],
      );
    }
    final selected = _selectedId ?? (data.tenants.isEmpty ? null : data.tenants.first.id);
    final needle = _query.toLowerCase();
    final visible = [
      for (final x in data.tenants)
        if (needle.isEmpty || x.name.toLowerCase().contains(needle) || '${x.ticketNumber ?? ''}'.contains(needle)) x,
    ];
    final list = AppCard(
      key: const ValueKey('plt-support-list'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('plt-support-search'),
            label: l.plt_search,
            hint: l.plt_support_search_hint,
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          SizedBox(height: t.spacing.sm),
          if (visible.isEmpty) PltMuted(l.plt_support_empty),
          for (final x in visible) _tenantTile(l, t, x, x.id == selected),
          if (tickets.isNotEmpty) ...[
            SizedBox(height: t.spacing.md),
            PltHeading(l.plt_tickets_heading),
            SizedBox(height: t.spacing.xs),
            for (final k in tickets) _ticketTile(l, t, k),
          ],
        ],
      ),
    );
    final panel = selected == null
        ? AppCard(child: PltMuted(l.plt_support_pick))
        : _TenantPanel(key: ValueKey('plt-panel-$selected'), tenantId: selected, onRequest: _request);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= pltWideBreakpoint;
      return ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(l.plt_support_title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: t.color.content.primary)),
              Wrap(spacing: 8, children: [
                StatusBadge(
                  key: const ValueKey('plt-p1-count'),
                  label: l.plt_p1_incidents(data.p1Incidents),
                  tone: data.p1Incidents > 0 ? StatusTone.danger : StatusTone.success,
                ),
                StatusBadge(key: const ValueKey('plt-open-tickets'), label: l.plt_tickets_open(data.openTickets), tone: StatusTone.warning),
              ]),
            ],
          ),
          SizedBox(height: t.spacing.md),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 340, child: list),
                SizedBox(width: t.spacing.md),
                Expanded(child: panel),
              ],
            )
          else ...[
            list,
            SizedBox(height: t.spacing.md),
            panel,
          ],
        ],
      );
    });
  }

  Widget _tenantTile(AppLocalizations l, ThemeTokens t, SupportTenantItem x, bool on) {
    final ticket = x.ticketNumber == null ? '' : ' · #${x.ticketNumber}';
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs + 2),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('plt-support-tenant-${x.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _selectedId = x.id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? t.color.border.accent : t.color.border.subtle, width: on ? 2 : 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(x.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      PltMuted('${pltHealthText(l, x.health, x.healthText)}$ticket'),
                    ],
                  ),
                ),
                StatusBadge(label: x.priority ?? l.plt_health_ok, tone: pltPriorityTone(x.priority)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ticketTile(AppLocalizations l, ThemeTokens t, SupportTicketItem k) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('plt-ticket-${k.id}'),
        onTap: () => setState(() => _selectedId = k.tenantId),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              StatusBadge(label: k.priority, tone: pltPriorityTone(k.priority)),
              const SizedBox(width: 8),
              Expanded(child: Text('#${k.number} · ${k.tenantName} · ${k.subject}', maxLines: 2, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TenantPanel extends ConsumerWidget {
  const _TenantPanel({super.key, required this.tenantId, required this.onRequest});

  final String tenantId;
  final Future<void> Function(SupportTenantPanel) onRequest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.pltL10n;
    final t = context.tokens;
    final async = ref.watch(supportTenantPanelProvider(tenantId));
    final p = async.valueOrNull;
    if (p == null) {
      return AppCard(
        child: async.hasError
            ? ErrorState(message: pltErrorMessage(l, async.error!), onRetry: () => ref.invalidate(supportTenantPanelProvider(tenantId)))
            : const PltLoading(),
      );
    }
    return AppCard(
      key: const ValueKey('plt-support-panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.plt_panel_title(p.name, p.city, p.outlets), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  PltMuted(l.plt_panel_subtitle(p.planName, p.appVersion, pltConsentLabel(l, p.accessLevel))),
                ],
              ),
              AppButton(
                key: const ValueKey('plt-request-session'),
                label: l.plt_request_session,
                variant: AppButtonVariant.primary,
                onPressed: () => onRequest(p),
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(width: 160, child: PltStatTile(label: l.plt_sig_error_rate, value: pltPct(p.errorRatePct), valueKey: const ValueKey('plt-sig-error-rate'))),
              SizedBox(width: 160, child: PltStatTile(label: l.plt_sig_failed_payments, value: '${p.failedPayments}', valueKey: const ValueKey('plt-sig-failed-payments'))),
              SizedBox(width: 160, child: PltStatTile(label: l.plt_sig_devices, value: '${p.devicesOnline} / ${p.devicesTotal}', valueKey: const ValueKey('plt-sig-devices'))),
              SizedBox(width: 160, child: PltStatTile(label: l.plt_sig_sync_backlog, value: '${p.syncBacklog}', valueKey: const ValueKey('plt-sig-sync'))),
            ],
          ),
          SizedBox(height: t.spacing.md),
          PltHeading(l.plt_live_logs),
          SizedBox(height: t.spacing.sm),
          LiveLogTail(key: ValueKey('plt-tail-$tenantId'), tenantId: tenantId),
        ],
      ),
    );
  }
}
