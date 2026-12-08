import 'dart:async';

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

/// `/platform/support/sessions/:id`: the live session. A countdown to the end, the actions (each asks for a
/// confirm), the "What happened" timeline, and the close-ticket card. The one-second timer is cancelled on
/// dispose; while the session still waits for the tenant's approval it also looks again every 5 seconds.
class SupportSessionScreen extends ConsumerStatefulWidget {
  const SupportSessionScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<SupportSessionScreen> createState() => _SupportSessionScreenState();
}

class _SupportSessionScreenState extends ConsumerState<SupportSessionScreen> {
  Timer? _ticker;
  int _ticks = 0;
  final _flag = TextEditingController();
  bool _flagSeeded = false;
  final _note = TextEditingController();
  final _message = TextEditingController();
  String _resolution = 'FIXED_CONFIG';
  bool _endSession = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _ticks++;
      final status = ref.read(supportSessionProvider(widget.sessionId)).valueOrNull?.status;
      if (status == SessionStatuses.requested && _ticks % 5 == 0) {
        ref.invalidate(supportSessionProvider(widget.sessionId));
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _flag.dispose();
    _note.dispose();
    _message.dispose();
    super.dispose();
  }

  void _refresh() => ref.invalidate(supportSessionProvider(widget.sessionId));

  void _goSupport() {
    final router = GoRouter.maybeOf(context);
    if (router != null) router.go('/platform/support');
  }

  String _actionTitle(AppLocalizations l, String a) {
    switch (a) {
      case SupportActions.refreshConfig:
        return l.plt_act_refresh;
      case SupportActions.clearPrintQueue:
        return l.plt_act_clear_queue;
      case SupportActions.restartApp:
        return l.plt_act_restart;
      case SupportActions.verboseLogs:
        return l.plt_act_verbose;
    }
    return l.plt_act_rollback;
  }

  String _actionHint(AppLocalizations l, String a) {
    switch (a) {
      case SupportActions.refreshConfig:
        return l.plt_act_refresh_hint;
      case SupportActions.clearPrintQueue:
        return l.plt_act_clear_queue_hint;
      case SupportActions.restartApp:
        return l.plt_act_restart_hint;
      case SupportActions.verboseLogs:
        return l.plt_act_verbose_hint;
    }
    return l.plt_act_rollback_hint;
  }

  Future<void> _run(String action) async {
    final l = context.pltL10n;
    String? target;
    if (action == SupportActions.rollbackFlag) {
      target = _flag.text.trim();
      if (target.isEmpty) {
        showAppToast(context, l.plt_err_flag_required);
        return;
      }
    }
    final ok = await showConfirmDialog(
      context,
      title: l.plt_act_confirm_title(_actionTitle(l, action)),
      message: l.plt_act_confirm_message,
      confirmLabel: l.plt_act_run,
      destructive: action == SupportActions.rollbackFlag,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformSupportRepositoryProvider).runAction(widget.sessionId, action, target: target);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, l.plt_toast_action_done(_actionTitle(l, action)));
      _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _addNote(String ticketId) async {
    final l = context.pltL10n;
    final text = _note.text.trim();
    if (text.isEmpty) return;
    try {
      await ref.read(platformSupportRepositoryProvider).addNote(ticketId, text);
      if (!mounted) return;
      _note.clear();
      _refresh();
    } catch (e) {
      if (mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _end() async {
    final l = context.pltL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.plt_end_title,
      message: l.plt_end_message,
      confirmLabel: l.plt_end_session,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(platformSupportRepositoryProvider).endSession(widget.sessionId);
      if (!mounted) return;
      showAppToast(context, l.plt_toast_session_ended);
      _refresh();
    } catch (e) {
      if (mounted) showAppToast(context, pltErrorMessage(l, e));
    }
  }

  Future<void> _close(SupportSessionDetail d) async {
    final l = context.pltL10n;
    final ticketId = d.ticketId;
    if (ticketId == null) return;
    if (_message.text.trim().isEmpty) {
      showAppToast(context, l.plt_err_message_required);
      return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(platformSupportRepositoryProvider);
      await repo.closeTicket(ticketId, resolution: _resolution, customerMessage: _message.text.trim());
      if (_endSession && d.isActive) await repo.endSession(widget.sessionId);
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, l.plt_toast_ticket_closed);
      ref.invalidate(supportTicketsProvider);
      ref.invalidate(supportOverviewProvider);
      _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, pltErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    final async = ref.watch(supportSessionProvider(widget.sessionId));
    final d = async.valueOrNull;
    if (d == null) {
      return ListView(padding: EdgeInsets.all(t.spacing.md), children: [
        async.hasError
            ? ErrorState(message: pltErrorMessage(l, async.error!), onRetry: _refresh)
            : const PltLoading(),
      ]);
    }
    if (!_flagSeeded) {
      _flagSeeded = true;
      _flag.text = d.flagHint ?? '';
    }
    final now = ref.watch(platformClockProvider)();
    final endsAt = d.endsAt;
    final remaining = endsAt == null ? 0 : endsAt.difference(now).inSeconds;
    final live = d.isActive && remaining > 0;
    final canAct = live && d.allowsActions && !_busy;
    final title = d.ticketNumber == null
        ? l.plt_session_page_title(d.tenantName)
        : l.plt_session_ticket_title(d.ticketNumber!, d.ticketSubject ?? '');

    final actions = AppCard(
      key: const ValueKey('plt-actions'),
      title: d.deviceName ?? d.tenantName,
      child: Column(
        children: [
          for (final a in SupportActions.all)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_actionTitle(l, a), style: const TextStyle(fontWeight: FontWeight.w700)),
                            PltMuted(_actionHint(l, a)),
                          ],
                        ),
                      ),
                      AppButton(
                        key: ValueKey('plt-action-$a'),
                        label: a == SupportActions.verboseLogs ? l.plt_act_turn_on : (a == SupportActions.rollbackFlag ? l.plt_act_roll_back : l.plt_act_run),
                        variant: a == SupportActions.rollbackFlag ? AppButtonVariant.danger : AppButtonVariant.secondary,
                        onPressed: canAct ? () => _run(a) : null,
                      ),
                    ],
                  ),
                  if (a == SupportActions.rollbackFlag) ...[
                    SizedBox(height: t.spacing.sm),
                    AppTextField(key: const ValueKey('plt-flag-key'), label: l.plt_flag_key, controller: _flag),
                  ],
                ],
              ),
            ),
        ],
      ),
    );

    final timeline = AppCard(
      key: const ValueKey('plt-timeline'),
      title: l.plt_what_happened,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (d.timeline.isEmpty) PltMuted(l.plt_timeline_empty),
          for (final e in d.timeline)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 64, child: PltMuted(pltClock(e.at).substring(0, 5))),
                  Expanded(child: Text(e.text)),
                ],
              ),
            ),
          if (d.ticketId != null) ...[
            SizedBox(height: t.spacing.sm),
            AppTextField(key: const ValueKey('plt-note'), label: l.plt_note_label, controller: _note),
            SizedBox(height: t.spacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(key: const ValueKey('plt-note-add'), label: l.plt_note_add, onPressed: () => _addNote(d.ticketId!)),
            ),
          ],
        ],
      ),
    );

    final close = d.ticketId == null
        ? null
        : AppCard(
            key: const ValueKey('plt-close-card'),
            title: l.plt_close_ticket_title,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSelect<String>(
                  key: const ValueKey('plt-resolution'),
                  label: l.plt_resolution,
                  value: _resolution,
                  items: [
                    AppSelectItem('FIXED_CONFIG', l.plt_res_config),
                    AppSelectItem('FIXED_RESTART', l.plt_res_restart),
                    AppSelectItem('CODE_FIX', l.plt_res_code),
                  ],
                  onChanged: (v) => setState(() => _resolution = v ?? _resolution),
                ),
                SizedBox(height: t.spacing.md),
                PltTextArea(key: const ValueKey('plt-customer-message'), label: l.plt_customer_message, controller: _message),
                SizedBox(height: t.spacing.sm),
                Row(
                  children: [
                    Checkbox(
                      key: const ValueKey('plt-end-session'),
                      value: _endSession,
                      onChanged: (v) => setState(() => _endSession = v ?? true),
                    ),
                    Expanded(child: Text(l.plt_end_session_now)),
                  ],
                ),
                SizedBox(height: t.spacing.sm),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(key: const ValueKey('plt-keep-open'), label: l.plt_keep_open, onPressed: _goSupport),
                    AppButton(
                      key: const ValueKey('plt-close-ticket'),
                      label: l.plt_close_notify,
                      variant: AppButtonVariant.primary,
                      loading: _busy,
                      onPressed: _busy ? null : () => _close(d),
                    ),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                PltMuted(l.plt_close_note),
              ],
            ),
          );

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= pltWideBreakpoint;
      final cards = <Widget>[actions, timeline, if (close != null) close];
      return ListView(
        children: [
          _banner(l, d, remaining, live),
          Padding(
            padding: EdgeInsets.all(t.spacing.md),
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
                        TextButton(key: const ValueKey('plt-back-support'), onPressed: _goSupport, child: Text(l.plt_tab_support)),
                        Text(title, key: const ValueKey('plt-session-title'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: t.color.content.primary)),
                      ],
                    ),
                    if (d.isActive)
                      AppButton(
                        key: const ValueKey('plt-end-now'),
                        label: l.plt_end_session,
                        variant: AppButtonVariant.danger,
                        onPressed: _end,
                      ),
                  ],
                ),
                SizedBox(height: t.spacing.md),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) SizedBox(width: t.spacing.md),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  )
                else
                  for (final w in cards) ...[w, SizedBox(height: t.spacing.md)],
              ],
            ),
          ),
        ],
      );
    });
  }

  Widget _banner(AppLocalizations l, SupportSessionDetail d, int remaining, bool live) {
    String text;
    StatusTone tone;
    if (d.status == SessionStatuses.requested) {
      text = l.plt_banner_waiting(d.tenantName);
      tone = StatusTone.info;
    } else if (d.isActive && live) {
      text = l.plt_banner_live(d.approvedBy ?? d.tenantName, d.deviceName ?? d.tenantName);
      tone = StatusTone.success;
    } else if (d.status == SessionStatuses.declined) {
      text = l.plt_banner_declined;
      tone = StatusTone.danger;
    } else {
      text = l.plt_banner_ended;
      tone = StatusTone.neutral;
    }
    return Column(
      key: const ValueKey('plt-session-banner'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(message: text, tone: tone),
        if (live)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              l.plt_banner_ends_in(pltCountdown(remaining)),
              key: const ValueKey('plt-countdown'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }
}
