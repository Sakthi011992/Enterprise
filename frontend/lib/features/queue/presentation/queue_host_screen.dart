import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/queue_models.dart';
import '../data/queue_providers.dart';
import '../data/queue_repository.dart';
import '../domain/queue_rules.dart';
import 'new_token_screen.dart';
import 'queue_dialogs.dart';
import 'queue_l10n.dart';
import 'queue_widgets.dart';

/// Below this width the desk uses the phone layout (cards and a full-screen form).
const double queuePhoneBreakpoint = 720;

/// From this width the new-token panel sits beside the list.
const double queueSplitBreakpoint = 1100;

/// `/queue`: the host desk. Stats, suggestion banner, filters, the list with
/// actions, the new-token panel and the WhatsApp replies feed. Design:
/// `QueueHost` (wide) and `MobileQueue` (phone).
class QueueHostScreen extends ConsumerStatefulWidget {
  const QueueHostScreen({super.key});

  @override
  ConsumerState<QueueHostScreen> createState() => _QueueHostScreenState();
}

class _QueueHostScreenState extends ConsumerState<QueueHostScreen> {
  String _status = QueueFilters.active;
  String _group = '';
  String _search = '';
  final Set<String> _busy = {};
  QueueEntry? _editing;

  /// Set by the last layout pass: phone cards or the wide desk.
  bool _phoneLayout = false;

  QueueRepository get _repo => ref.read(queueRepositoryProvider);

  void _refresh() {
    ref.invalidate(queueEntriesProvider);
    ref.invalidate(queueStatsProvider);
    ref.invalidate(queueSuggestionsProvider);
  }

  /// Runs one request for [id], toasts the result and refreshes the lists.
  Future<void> _run<T>(
    String id,
    Future<T> Function() call, {
    String Function(T result)? success,
  }) async {
    final l = context.queueL10n;
    setState(() => _busy.add(id));
    try {
      final result = await call();
      if (mounted && success != null) showAppToast(context, success(result));
    } catch (e) {
      if (mounted) showAppToast(context, queueErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
      _refresh();
    }
  }

  Future<void> _onAction(QueueEntry e, QueueAction action) async {
    final l = context.queueL10n;
    switch (action) {
      case QueueAction.call:
      case QueueAction.recall:
        await _run(e.id, () => _repo.call(e.id), success: (_) => l.queue_called_toast(e.token));
      case QueueAction.hold:
        await _run(e.id, () => _repo.hold(e.id), success: (_) => l.queue_held_toast(e.token));
      case QueueAction.resume:
        await _run(e.id, () => _repo.resume(e.id), success: (_) => l.queue_resumed_toast(e.token));
      case QueueAction.seat:
        final tableId = await showSeatDialog(context, entry: e);
        if (tableId == null || !mounted) return;
        await _run(
          e.id,
          () => _repo.seat(e.id, tableId: tableId),
          success: (QueueEntry r) => l.queue_seated_toast(e.token, r.table?.name ?? '—'),
        );
      case QueueAction.noShow:
        final ok = await showConfirmDialog(
          context,
          title: l.queue_no_show_title(e.token),
          message: l.queue_no_show_message(e.guestName),
          confirmLabel: l.queue_action_no_show,
          destructive: true,
        );
        if (!ok || !mounted) return;
        await _run(e.id, () => _repo.noShow(e.id), success: (_) => l.queue_no_show_toast(e.token));
      case QueueAction.cancel:
        final ok = await showConfirmDialog(
          context,
          title: l.queue_cancel_title(e.token),
          message: l.queue_cancel_message(e.guestName),
          confirmLabel: l.queue_action_cancel,
          destructive: true,
        );
        if (!ok || !mounted) return;
        await _run(e.id, () => _repo.cancel(e.id), success: (_) => l.queue_cancel_toast(e.token));
      case QueueAction.edit:
        _edit(e);
      case QueueAction.linkTab:
        final tabId = await showLinkTabDialog(context, entry: e);
        if (tabId == null || !mounted) return;
        await _run(
          e.id,
          () => _repo.linkTab(e.id, tabId: tabId),
          success: (QueueEntry r) => l.queue_linked_toast(e.token, r.tab?.number ?? '—'),
        );
      case QueueAction.print:
        await _run(e.id, () => _repo.print(e.id), success: (_) => l.queue_printed_toast(e.token));
      case QueueAction.messages:
        await showQueueMessagesSheet(context, entry: e);
    }
  }

  void _edit(QueueEntry e) {
    final canEdit = ref.read(canProvider((Perm.guestsQueue, AccessLevel.edit)));
    if (_phoneLayout) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => NewTokenScreen(editing: e, canEdit: canEdit)),
      );
    } else {
      setState(() => _editing = e);
    }
  }

  Future<void> _callSuggested(QueueSuggestion s) => _run(
        s.entry.id,
        () => _repo.call(s.entry.id),
        success: (_) => context.queueL10n.queue_called_toast(s.entry.token),
      );

  Future<void> _pickAnother(QueueSuggestion s) async {
    final chosen = await showPickAnotherDialog(context, suggestion: s);
    if (chosen == null || !mounted) return;
    await _run(
      chosen.id,
      () => _repo.call(chosen.id),
      success: (_) => context.queueL10n.queue_called_toast(chosen.token),
    );
  }

  Future<void> _togglePause(QueueConfig config) async {
    final l = context.queueL10n;
    final pause = !config.paused;
    try {
      await _repo.setPaused(pause);
      if (mounted) showAppToast(context, pause ? l.queue_paused_toast : l.queue_resumed_queue_toast);
    } catch (e) {
      if (mounted) showAppToast(context, queueErrorMessage(l, e));
    } finally {
      ref.invalidate(queueConfigProvider);
    }
  }

  List<QueueEntry> _visible(List<QueueEntry> rows) {
    final q = _search.trim().toLowerCase();
    return [
      for (final e in rows)
        if ((_group.isEmpty || e.group == _group) &&
            (q.isEmpty ||
                e.token.toLowerCase().contains(q) ||
                e.guestName.toLowerCase().contains(q) ||
                e.phoneMasked.toLowerCase().contains(q)))
          e,
    ];
  }

  List<Widget> _filters(BuildContext context) {
    final l = context.queueL10n;
    return [
      SizedBox(
        width: 190,
        child: AppSelect<String>(
          key: const ValueKey('queue-group-filter'),
          label: l.queue_filter_party,
          value: _group,
          items: [
            AppSelectItem('', l.queue_filter_all_parties),
            AppSelectItem(QueueGroups.a, l.queue_filter_group_a),
            AppSelectItem(QueueGroups.b, l.queue_filter_group_b),
            AppSelectItem(QueueGroups.c, l.queue_filter_group_c),
          ],
          onChanged: (v) => setState(() => _group = v ?? ''),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(queueLiveProvider);
    final t = context.tokens;
    final l = context.queueL10n;
    final canView = can(ref, Perm.guestsQueue, AccessLevel.view);
    final canEdit = can(ref, Perm.guestsQueue, AccessLevel.edit);
    final canSettings = can(ref, Perm.adminSettings, AccessLevel.view);

    if (!canView) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.queue_no_access)));
    }

    final config = ref.watch(queueConfigProvider).valueOrNull;
    final stats = ref.watch(queueStatsProvider).valueOrNull;
    final suggestions = ref.watch(queueSuggestionsProvider).valueOrNull ?? const [];
    final entries = ref.watch(queueEntriesProvider(_status));
    final replySources = [
      ...?ref.watch(queueEntriesProvider(QueueFilters.active)).valueOrNull,
      ...?ref.watch(queueEntriesProvider(QueueFilters.closed)).valueOrNull,
    ];
    final handlers = QueueHandlers(onAction: _onAction, canEdit: canEdit, busy: _busy);

    final paused = config?.paused ?? false;
    final pauseButton = AppButton(
      key: const ValueKey('queue-pause'),
      label: paused ? l.queue_resume_queue : l.queue_pause_queue,
      icon: paused ? Icons.play_arrow : Icons.pause,
      onPressed: canEdit && config != null ? () => _togglePause(config) : null,
    );

    return LayoutBuilder(builder: (context, c) {
      final phone = c.maxWidth < queuePhoneBreakpoint;
      _phoneLayout = phone;
      final split = c.maxWidth >= queueSplitBreakpoint;

      final banners = <Widget>[
        if (paused)
          AppBanner(
            key: const ValueKey('queue-paused-banner'),
            message: l.queue_paused_banner,
            actionLabel: canEdit ? l.queue_resume_queue : null,
            onAction: canEdit && config != null ? () => _togglePause(config) : null,
          ),
        // One suggestion at a time keeps the desk calm; Pick another covers the rest.
        for (final s in suggestions.take(1))
          QueueSuggestionBanner(
            key: ValueKey('queue-suggestion-${s.table.id}'),
            suggestion: s,
            canEdit: canEdit,
            busy: _busy.contains(s.entry.id),
            onCall: () => _callSuggested(s),
            onPickAnother: () => _pickAnother(s),
          ),
      ];

      final statusBar = AppSegmentedBar(
        key: const ValueKey('queue-status-filter'),
        maxWidth: 760,
        segments: [
          for (final (v, label) in [
            (QueueFilters.active, l.queue_filter_active),
            (QueueFilters.called, l.queue_filter_called),
            (QueueFilters.onHold, l.queue_filter_on_hold),
            (QueueFilters.seated, l.queue_filter_seated),
            (QueueFilters.closed, l.queue_filter_closed),
          ])
            AppSegment(
              key: ValueKey('queue-status-$v'),
              label: label,
              selected: _status == v,
              onTap: () => setState(() => _status = v),
            ),
        ],
      );

      final Widget list = entries.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList()),
        error: (e, _) => ErrorState(message: queueErrorMessage(l, e), onRetry: _refresh),
        data: (rows) {
          final shown = _visible(rows);
          if (phone) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.sm,
                  children: _filters(context),
                ),
                SizedBox(height: t.spacing.md),
                if (shown.isEmpty)
                  EmptyState(
                    title: l.queue_empty_title,
                    message: l.queue_empty_message,
                    icon: Icons.groups_2_outlined,
                  )
                else
                  for (final e in shown) ...[
                    QueueEntryCard(entry: e, handlers: handlers),
                    SizedBox(height: t.spacing.sm + 4),
                  ],
              ],
            );
          }
          return AppCard(
            padding: EdgeInsets.all(t.spacing.md),
            child: QueueTableView(
              rows: shown,
              handlers: handlers,
              onSearch: (s) => setState(() => _search = s),
              filters: _filters(context),
            ),
          );
        },
      );

      final replies = QueueRepliesFeed(replies: repliesOf(replySources));
      final panel = QueueTokenPanel(
        editing: _editing,
        canEdit: canEdit,
        onDone: () => setState(() => _editing = null),
        onClose: () => setState(() => _editing = null),
      );

      final Widget body;
      if (phone) {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            statusBar,
            SizedBox(height: t.spacing.sm),
            if (stats != null) QueueStatsStrip(stats: stats, compact: true),
            for (final b in banners) ...[SizedBox(height: t.spacing.sm + 4), b],
            SizedBox(height: t.spacing.md),
            list,
            SizedBox(height: t.spacing.sm),
            replies,
            const SizedBox(height: 88),
          ],
        );
      } else {
        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final b in banners) ...[b, SizedBox(height: t.spacing.md)],
            list,
          ],
        );
        final side = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [panel, SizedBox(height: t.spacing.md), replies],
        );
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: statusBar),
            SizedBox(height: t.spacing.md),
            if (stats != null) ...[QueueStatsStrip(stats: stats), SizedBox(height: t.spacing.md)],
            if (split)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  SizedBox(width: t.spacing.md),
                  SizedBox(width: 360, child: side),
                ],
              )
            else ...[main, SizedBox(height: t.spacing.md), side],
          ],
        );
      }

      final header = PageHeader(
        title: l.queue_title,
        breadcrumb: l.queue_breadcrumb,
        actions: [
          pauseButton,
          if (canSettings && !phone)
            AppButton(
              key: const ValueKey('queue-settings-link'),
              label: l.queue_settings_button,
              onPressed: () => context.go('/settings/queue'),
            ),
          if (!phone)
            AppButton(
              key: const ValueKey('queue-monitor-link'),
              label: l.queue_open_monitor,
              onPressed: () => context.push('/queue/monitor'),
            ),
        ],
      );

      final content = SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
              child: body,
            ),
          ],
        ),
      );

      final scaffold = Scaffold(
        key: const ValueKey('queue-host-screen'),
        body: SafeArea(child: content),
        floatingActionButton: phone && canEdit
            ? FloatingActionButton.extended(
                key: const ValueKey('queue-new-token-fab'),
                backgroundColor: t.color.background.accent,
                foregroundColor: t.color.content.onAccent,
                icon: const Icon(Icons.add),
                label: Text(l.queue_new_token),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const NewTokenScreen()),
                ),
              )
            : null,
      );
      return phone ? DensityScope(density: AppDensity.pos, child: scaffold) : scaffold;
    });
  }
}
