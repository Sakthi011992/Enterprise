import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../subscription/data/sub_file_saver.dart';
import '../../subscription/presentation/subscription_format.dart';
import '../data/monitoring_models.dart';
import '../data/monitoring_providers.dart';
import '../data/monitoring_repository.dart';
import 'ticket_dialogs.dart';

/// `/settings/monitoring`: what support can see (consent), system health, recent issues,
/// automatic checks, the support access log, tickets, "End all support access" and log download.
/// Needs `support.manage`; changes need EDIT.
class MonitoringScreen extends ConsumerStatefulWidget {
  const MonitoringScreen({super.key});

  @override
  ConsumerState<MonitoringScreen> createState() => _MonitoringScreenState();
}

class _MonitoringScreenState extends ConsumerState<MonitoringScreen> {
  void _refreshAll() {
    ref.invalidate(consentProvider);
    ref.invalidate(accessLogProvider);
    ref.invalidate(healthProvider);
  }

  Future<void> _setLevel(String level) async {
    final l = context.subL10n;
    try {
      await ref.read(monitoringRepositoryProvider).setConsent(level);
      _refreshAll();
      if (mounted) showAppToast(context, l.sub_consent_saved);
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  Future<void> _endAll() async {
    final l = context.subL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.sub_end_all_title,
      message: l.sub_end_all_body,
      confirmLabel: l.sub_end_all_confirm,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(monitoringRepositoryProvider).endAllAccess();
      _refreshAll();
      ref.invalidate(supportSessionsProvider);
      if (mounted) showAppToast(context, l.sub_end_all_done);
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  Future<void> _download() async {
    final l = context.subL10n;
    try {
      final repo = ref.read(monitoringRepositoryProvider);
      final issues = await repo.issues();
      final checks = await repo.checks();
      final health = await repo.health();
      final bundle = {
        'health': {
          'overall': health.overall,
          'appVersion': health.appVersion,
          'tiles': [for (final t in health.tiles) {'key': t.key, 'status': t.status, 'text': t.text}],
        },
        'issues': [
          for (final i in issues)
            {
              'time': i.time?.toUtc().toIso8601String(),
              'device': i.device,
              'issue': i.issue,
              'count': i.count,
              'status': i.status,
            },
        ],
        'checks': [
          for (final c in checks) {'check': c.check, 'ok': c.ok, 'durationMs': c.durationMs, 'detail': c.detail},
        ],
      };
      await ref.read(subFileSaverProvider)('my-logs.json', utf8.encode(const JsonEncoder.withIndent('  ').convert(bundle)));
      if (mounted) showAppToast(context, l.sub_logs_saved);
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  Future<void> _raise() async {
    final l = context.subL10n;
    final ticket = await showRaiseTicketDialog(context);
    if (ticket != null && mounted) showAppToast(context, l.sub_ticket_sent(ticket.number));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final canView = can(ref, Perm.supportManage, AccessLevel.view);
    final canEdit = can(ref, Perm.supportManage, AccessLevel.edit);
    final consent = ref.watch(consentProvider);

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.sub_no_access);
    } else {
      body = SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              key: const ValueKey('mon-consent-card'),
              title: l.sub_consent_title,
              child: consent.when(
                skipLoadingOnReload: true,
                loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
                error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(consentProvider)),
                data: (c) => _ConsentCards(consent: c, canEdit: canEdit, onPick: _setLevel),
              ),
            ),
            SizedBox(height: t.spacing.md),
            const _HealthCard(),
            SizedBox(height: t.spacing.md),
            const _IssuesCard(),
            SizedBox(height: t.spacing.md),
            const _ChecksCard(),
            SizedBox(height: t.spacing.md),
            const TicketsCard(),
            SizedBox(height: t.spacing.md),
            AppCard(
              key: const ValueKey('mon-access-card'),
              title: l.sub_access_log_title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _AccessLog(),
                  SizedBox(height: t.spacing.md),
                  AppButton(
                    key: const ValueKey('mon-end-all'),
                    label: l.sub_end_all_button,
                    variant: AppButtonVariant.danger,
                    icon: Icons.block,
                    onPressed: canEdit ? _endAll : null,
                  ),
                ],
              ),
            ),
            SizedBox(height: t.spacing.lg),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: l.sub_mon_title,
                breadcrumb: l.sub_breadcrumb,
                actions: [
                  if (canView) ...[
                    AppButton(
                      key: const ValueKey('mon-download'),
                      label: l.sub_download_logs,
                      icon: Icons.download_outlined,
                      onPressed: _download,
                    ),
                    AppButton(
                      key: const ValueKey('mon-raise-ticket'),
                      label: l.sub_raise_ticket,
                      variant: AppButtonVariant.primary,
                      onPressed: _raise,
                    ),
                  ],
                ],
              ),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

String _levelTitle(AppLocalizations l, String level) => switch (level) {
      'OFF' => l.sub_level_off,
      'ERRORS_ONLY' => l.sub_level_errors,
      'STANDARD' => l.sub_level_standard,
      'FULL_DIAGNOSTIC' => l.sub_level_full,
      _ => l.sub_level_live,
    };

String _levelBody(AppLocalizations l, String level) => switch (level) {
      'OFF' => l.sub_level_off_body,
      'ERRORS_ONLY' => l.sub_level_errors_body,
      'STANDARD' => l.sub_level_standard_body,
      'FULL_DIAGNOSTIC' => l.sub_level_full_body,
      _ => l.sub_level_live_body,
    };

class _ConsentCards extends StatelessWidget {
  const _ConsentCards({required this.consent, required this.canEdit, required this.onPick});

  final ConsentState consent;
  final bool canEdit;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.sub_consent_hint, style: Theme.of(context).textTheme.bodyMedium),
        SizedBox(height: t.spacing.md),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final level in [...consentLevels, 'LIVE'])
              SizedBox(
                width: 210,
                child: _LevelCard(
                  level: level,
                  selected: level == consent.level,
                  // The live session is approved each time, so it is information, not a choice.
                  onTap: level == 'LIVE' || !canEdit ? null : () => onPick(level),
                ),
              ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        Text(l.sub_masking_note, key: const ValueKey('mon-masking-note'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.level, required this.selected, required this.onTap});

  final String level;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('mon-level-$level'),
        borderRadius: BorderRadius.circular(t.radius.md),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(t.spacing.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(t.radius.md),
            color: selected ? context.ext.accentSubtle : null,
            border: Border.all(
              color: selected ? t.color.border.accent : t.color.border.standard,
              width: selected ? t.borderWidth.thick : t.borderWidth.hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 18),
                  SizedBox(width: t.spacing.xs),
                  Expanded(child: Text(_levelTitle(l, level), style: Theme.of(context).textTheme.titleSmall)),
                ],
              ),
              SizedBox(height: t.spacing.xs),
              Text(_levelBody(l, level), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

StatusTone _healthTone(String status) => switch (status) {
      'OK' => StatusTone.success,
      'WARN' => StatusTone.warning,
      _ => StatusTone.danger,
    };

String _tileTitle(AppLocalizations l, String key) => switch (key) {
      'pos_sync' => l.sub_tile_pos_sync,
      'printers' => l.sub_tile_printers,
      'payments' => l.sub_tile_payments,
      'whatsapp' => l.sub_tile_whatsapp,
      'screens' => l.sub_tile_screens,
      'offline_queue' => l.sub_tile_offline_queue,
      'online_channels' => l.sub_tile_online,
      _ => key,
    };

class _HealthCard extends ConsumerWidget {
  const _HealthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final t = context.tokens;
    final health = ref.watch(healthProvider);
    return AppCard(
      key: const ValueKey('mon-health-card'),
      title: l.sub_health_title,
      child: health.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
        error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(healthProvider)),
        data: (h) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge(
              key: const ValueKey('mon-overall'),
              label: switch (h.overall) {
                'OK' => l.sub_health_ok,
                'WARN' => l.sub_health_warn,
                _ => l.sub_health_down,
              },
              tone: _healthTone(h.overall),
            ),
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                for (final tile in h.tiles)
                  Container(
                    key: ValueKey('mon-tile-${tile.key}'),
                    width: 170,
                    padding: EdgeInsets.all(t.spacing.sm),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(t.radius.md),
                      border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_tileTitle(l, tile.key), style: Theme.of(context).textTheme.titleSmall),
                        SizedBox(height: t.spacing.xs),
                        StatusBadge(label: tile.text.isEmpty ? tile.status : tile.text, tone: _healthTone(tile.status)),
                      ],
                    ),
                  ),
              ],
            ),
            if (h.appVersion != null) ...[
              SizedBox(height: t.spacing.sm),
              Text(l.sub_app_version(h.appVersion!), key: const ValueKey('mon-app-version')),
            ],
          ],
        ),
      ),
    );
  }
}

class _IssuesCard extends ConsumerWidget {
  const _IssuesCard();

  Future<void> _act(BuildContext context, WidgetRef ref, IssueRow row, String action) async {
    final l = context.subL10n;
    try {
      await ref.read(monitoringRepositoryProvider).issueAction(row.id, action);
      ref.invalidate(issuesProvider);
      if (context.mounted) showAppToast(context, l.sub_issue_action_sent);
    } catch (e) {
      if (context.mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final t = context.tokens;
    final issues = ref.watch(issuesProvider);
    return AppCard(
      key: const ValueKey('mon-issues-card'),
      title: l.sub_issues_title,
      child: issues.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
        error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(issuesProvider)),
        data: (rows) => rows.isEmpty
            ? Text(l.sub_issues_empty)
            : Column(
                children: [
                  for (final r in rows) ...[
                    Wrap(
                      key: ValueKey('mon-issue-${r.id}'),
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: t.spacing.md,
                      runSpacing: t.spacing.xs,
                      children: [
                        SizedBox(width: 90, child: Text(r.time == null ? '' : subTime(r.time!))),
                        SizedBox(width: 160, child: Text(r.device)),
                        SizedBox(width: 260, child: Text(r.issue)),
                        Text('×${r.count}'),
                        StatusBadge(label: _issueStatus(l, r.status), tone: _issueTone(r.status)),
                        for (final a in r.actions)
                          AppButton(
                            key: ValueKey('mon-issue-${r.id}-$a'),
                            label: a == 'RETRY' ? l.sub_issue_retry : l.sub_issue_restart,
                            onPressed: () => _act(context, ref, r, a),
                          ),
                      ],
                    ),
                    SizedBox(height: t.spacing.sm),
                  ],
                ],
              ),
      ),
    );
  }
}

StatusTone _issueTone(String status) => switch (status) {
      'AUTO_FIXED' || 'RESOLVED' => StatusTone.success,
      'SENT_TO_SUPPORT' => StatusTone.info,
      _ => StatusTone.warning,
    };

String _issueStatus(AppLocalizations l, String status) => switch (status) {
      'AUTO_FIXED' => l.sub_issue_auto_fixed,
      'SENT_TO_SUPPORT' => l.sub_issue_sent,
      'RESOLVED' => l.sub_issue_resolved,
      _ => l.sub_issue_open,
    };

class _ChecksCard extends ConsumerWidget {
  const _ChecksCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final t = context.tokens;
    final checks = ref.watch(checksProvider);
    return AppCard(
      key: const ValueKey('mon-checks-card'),
      title: l.sub_checks_title,
      child: checks.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
        error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(checksProvider)),
        data: (rows) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.sub_checks_every, style: Theme.of(context).textTheme.bodySmall),
            SizedBox(height: t.spacing.sm),
            for (final c in rows)
              Padding(
                padding: EdgeInsets.only(bottom: t.spacing.xs),
                child: Row(
                  key: ValueKey('mon-check-${c.check}'),
                  children: [
                    StatusBadge(label: c.ok ? l.sub_check_pass : l.sub_check_fail, tone: c.ok ? StatusTone.success : StatusTone.danger),
                    SizedBox(width: t.spacing.sm),
                    Expanded(child: Text(c.detail == null || c.detail!.isEmpty ? c.check : '${c.check} · ${c.detail}')),
                    Text('${c.durationMs} ms'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccessLog extends ConsumerWidget {
  const _AccessLog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final log = ref.watch(accessLogProvider);
    return log.when(
      skipLoadingOnReload: true,
      loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
      error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(accessLogProvider)),
      data: (rows) => rows.isEmpty
          ? Text(l.sub_access_log_empty)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      rows[i].at == null ? rows[i].text : '${subDate(rows[i].at!.toIso8601String())} · ${rows[i].text}',
                      key: ValueKey('mon-log-$i'),
                    ),
                  ),
              ],
            ),
    );
  }
}
