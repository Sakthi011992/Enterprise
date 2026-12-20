import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/queue_models.dart';
import '../domain/queue_rules.dart';
import 'queue_l10n.dart';

/// What the rows and cards need to run an action: one callback, and whether
/// the user may change the queue (EDIT on `guests.queue`).
class QueueHandlers {
  const QueueHandlers({
    required this.onAction,
    this.canEdit = true,
    this.busy = const {},
  });

  final void Function(QueueEntry entry, QueueAction action) onAction;
  final bool canEdit;

  /// Entry ids with a request in flight.
  final Set<String> busy;
}

/// The five numbers above the list (board `Queue summary`).
class QueueStatsStrip extends StatelessWidget {
  const QueueStatsStrip({super.key, required this.stats, this.compact = false});

  final QueueStats stats;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final items = <(String, String, String)>[
      ('waiting', l.queue_stat_waiting, '${stats.waiting}'),
      ('avg', l.queue_stat_avg_wait, l.queue_minutes_short(stats.avgWaitMinutes)),
      ('longest', l.queue_stat_longest_wait, l.queue_minutes_short(stats.longestWaitMinutes)),
      ('seated', l.queue_stat_seated_today, '${stats.seatedToday}'),
      ('noshow', l.queue_stat_no_shows, '${stats.noShows}'),
    ];
    return Semantics(
      container: true,
      label: l.queue_stats_label,
      child: LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 840 ? 5 : (c.maxWidth >= 480 ? 3 : 2);
        final gap = t.spacing.md;
        final width = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (key, label, value) in items)
              SizedBox(
                width: width.floorToDouble(),
                child: AppCard(
                  key: ValueKey('queue-stat-$key'),
                  padding: EdgeInsets.all(compact ? t.spacing.sm + 4 : t.spacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: t.color.content.secondary)),
                      SizedBox(height: t.spacing.xs),
                      Text(value,
                          key: ValueKey('queue-stat-$key-value'),
                          style: (compact
                                  ? Theme.of(context).textTheme.titleLarge
                                  : Theme.of(context).textTheme.headlineSmall)
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

/// "Table R5 (2 seats, Rooftop) is free" with the best party and Call /
/// Pick another (board `match`, PLAN 2.6 `queue.suggestion`).
class QueueSuggestionBanner extends StatelessWidget {
  const QueueSuggestionBanner({
    super.key,
    required this.suggestion,
    required this.onCall,
    required this.onPickAnother,
    this.canEdit = true,
    this.busy = false,
  });

  final QueueSuggestion suggestion;
  final VoidCallback onCall;
  final VoidCallback onPickAnother;
  final bool canEdit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final text = Theme.of(context).textTheme;
    final table = suggestion.table;
    final e = suggestion.entry;
    final prefers = e.area == null ? l.queue_match_any_area : l.queue_match_prefers(e.area!.name.toLowerCase());
    final detail = [
      l.queue_match_best(e.token),
      e.guestName,
      l.queue_guests(e.partySize),
      prefers,
      l.queue_match_waited(e.waitedMinutes),
    ].join(' · ');
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        key: const ValueKey('queue-suggestion'),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm + 4),
        decoration: BoxDecoration(
          color: context.ext.successSubtle,
          borderRadius: BorderRadius.circular(t.radius.lg),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: t.spacing.md,
          runSpacing: t.spacing.sm,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.auto_awesome, size: 18, color: context.ext.onSuccessSubtle),
                  SizedBox(width: t.spacing.sm),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.queue_match_title(table.name, table.seats, table.areaName ?? '—'),
                          style: text.titleSmall?.copyWith(
                              color: context.ext.onSuccessSubtle, fontWeight: FontWeight.w700),
                        ),
                        Text(detail,
                            key: const ValueKey('queue-suggestion-detail'),
                            style: text.bodySmall?.copyWith(color: context.ext.onSuccessSubtle)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  key: const ValueKey('queue-pick-another'),
                  label: l.queue_pick_another,
                  variant: AppButtonVariant.ghost,
                  onPressed: canEdit && !busy ? onPickAnother : null,
                ),
                AppButton(
                  key: const ValueKey('queue-call-suggested'),
                  label: l.queue_call_token(e.token),
                  variant: AppButtonVariant.primary,
                  loading: busy,
                  onPressed: canEdit && !busy ? onCall : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Minutes waited, coloured by how late it is.
class WaitedBadge extends StatelessWidget {
  const WaitedBadge({super.key, required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) => StatusBadge(
        label: context.queueL10n.queue_minutes_short(minutes),
        tone: waitTone(minutes),
      );
}

/// Status pill of one entry.
class QueueStatusBadge extends StatelessWidget {
  const QueueStatusBadge({super.key, required this.entry, this.now});

  final QueueEntry entry;
  final DateTime? now;

  @override
  Widget build(BuildContext context) => StatusBadge(
        key: ValueKey('queue-status-${entry.id}'),
        label: queueStatusLabel(context.queueL10n, entry, now: now),
        tone: queueStatusTone(entry),
      );
}

/// Primary action buttons of a row plus the "more" menu. Without EDIT the
/// buttons stay visible but disabled; Messages stays open (VIEW).
class QueueActionButtons extends StatelessWidget {
  const QueueActionButtons({super.key, required this.entry, required this.handlers});

  final QueueEntry entry;
  final QueueHandlers handlers;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final busy = handlers.busy.contains(entry.id);
    bool enabled(QueueAction a) => !busy && (!actionNeedsEdit(a) || handlers.canEdit);

    final primary = primaryActions(entry.status);
    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < primary.length; i++)
          AppButton(
            key: ValueKey('act-${entry.id}-${primary[i].name}'),
            label: queueActionLabel(l, primary[i]),
            size: AppControlSize.sm,
            variant: switch (primary[i]) {
              QueueAction.seat => AppButtonVariant.primary,
              QueueAction.cancel || QueueAction.noShow => AppButtonVariant.danger,
              _ => AppButtonVariant.secondary,
            },
            onPressed: enabled(primary[i]) ? () => handlers.onAction(entry, primary[i]) : null,
          ),
        PopupMenuButton<QueueAction>(
          key: ValueKey('queue-menu-${entry.id}'),
          tooltip: l.queue_more_actions,
          icon: const Icon(Icons.more_vert),
          enabled: !busy,
          onSelected: (a) => handlers.onAction(entry, a),
          itemBuilder: (context) => [
            for (final a in menuActions(entry.status))
              PopupMenuItem<QueueAction>(
                key: ValueKey('menu-${entry.id}-${a.name}'),
                value: a,
                enabled: !actionNeedsEdit(a) || handlers.canEdit,
                child: Text(queueActionLabel(l, a)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Guest name with the linked bar tab as a small pill.
class _GuestCell extends StatelessWidget {
  const _GuestCell({required this.entry});

  final QueueEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final tab = entry.tab;
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(entry.guestName),
        if (tab != null) StatusBadge(label: l.queue_tab_pill(tab.number)),
      ],
    );
  }
}

/// The wide list (board `QueueHost` table). Called rows are highlighted.
class QueueTableView extends StatelessWidget {
  const QueueTableView({
    super.key,
    required this.rows,
    required this.handlers,
    this.onSearch,
    this.filters = const [],
    this.now,
  });

  final List<QueueEntry> rows;
  final QueueHandlers handlers;
  final ValueChanged<String>? onSearch;
  final List<Widget> filters;
  final DateTime? now;

  /// Below this width the table scrolls sideways instead of squeezing.
  static const double minWidth = 1060;

  @override
  Widget build(BuildContext context) {
    final l = context.queueL10n;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth.isFinite && c.maxWidth > minWidth ? c.maxWidth : minWidth;
      final table = SizedBox(
        width: width,
        child: AppDataTable<QueueEntry>(
          searchHint: l.queue_search_hint,
          onSearch: onSearch,
          filters: filters,
          rows: rows,
          selected: {for (final e in rows) if (e.isCalled) e},
          empty: EmptyState(
            title: l.queue_empty_title,
            message: l.queue_empty_message,
            icon: Icons.groups_2_outlined,
          ),
          columns: [
            AppColumn<QueueEntry>(
              label: l.queue_col_token,
              width: 84,
              cell: (e) => Text(e.token,
                  key: ValueKey('queue-token-${e.id}'),
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_guest,
              width: 190,
              cell: (e) => _GuestCell(entry: e),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_party,
              width: 64,
              cell: (e) => Text('${e.partySize}'),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_prefers,
              width: 100,
              cell: (e) => Text(queueAreaLabel(l, e.area)),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_waited,
              width: 100,
              cell: (e) => WaitedBadge(minutes: e.waitedMinutes),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_whatsapp,
              width: 140,
              cell: (e) => Text(
                queueWhatsAppLabel(l, e),
                key: ValueKey('queue-wa-${e.id}'),
                style: text.bodySmall?.copyWith(
                  color: e.lastMessage?.status == QueueMessageStatuses.failed
                      ? t.color.content.danger
                      : t.color.content.secondary,
                ),
              ),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_status,
              width: 130,
              cell: (e) => QueueStatusBadge(entry: e, now: now),
            ),
            AppColumn<QueueEntry>(
              label: l.queue_col_actions,
              cell: (e) => QueueActionButtons(entry: e, handlers: handlers),
            ),
          ],
        ),
      );
      if (width <= c.maxWidth) return table;
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: table);
    });
  }
}

/// One entry on a phone (board `MobileQueue` list cards).
class QueueEntryCard extends StatelessWidget {
  const QueueEntryCard({super.key, required this.entry, required this.handlers, this.now});

  final QueueEntry entry;
  final QueueHandlers handlers;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final text = Theme.of(context).textTheme;
    final e = entry;
    final secondary = text.bodySmall?.copyWith(color: t.color.content.secondary);
    return Container(
      key: ValueKey('queue-card-${e.id}'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: e.isCalled ? context.ext.accentSubtle : t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(e.token, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              SizedBox(width: t.spacing.sm),
              Expanded(child: _GuestCell(entry: e)),
              QueueStatusBadge(entry: e, now: now),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.queue_guests(e.partySize), style: secondary),
              Text(l.queue_card_prefers(queueAreaLabel(l, e.area)), style: secondary),
              WaitedBadge(minutes: e.waitedMinutes),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(queueWhatsAppLabel(l, e), style: secondary),
          SizedBox(height: t.spacing.sm),
          QueueActionButtons(entry: e, handlers: handlers),
        ],
      ),
    );
  }
}

/// Latest guest replies of today, newest first (board `WhatsApp replies`).
List<QueueEntry> repliesOf(Iterable<QueueEntry> entries, {int limit = 5}) {
  final withReply = [
    for (final e in entries)
      if (e.lastReply != null && e.lastReply!.isNotEmpty) e,
  ]..sort((a, b) => (b.closedAt ?? b.calledAt ?? b.createdAt)
      .compareTo(a.closedAt ?? a.calledAt ?? a.createdAt));
  return withReply.take(limit).toList();
}

class QueueRepliesFeed extends StatelessWidget {
  const QueueRepliesFeed({super.key, required this.replies});

  final List<QueueEntry> replies;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.queueL10n;
    final text = Theme.of(context).textTheme;
    String suffix(QueueEntry e) {
      if (e.status == QueueStatuses.cancelled) return l.queue_reply_token_removed;
      if (e.graceExtended) return l.queue_reply_grace_extended;
      if ((e.lastReply ?? '').toUpperCase() == 'STATUS' && e.position != null) {
        return l.queue_reply_status_position(e.position!);
      }
      return '';
    }

    return AppCard(
      key: const ValueKey('queue-replies'),
      title: l.queue_replies_title,
      child: replies.isEmpty
          ? Text(l.queue_replies_empty,
              style: text.bodySmall?.copyWith(color: t.color.content.secondary))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in replies)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 2),
                    child: Text.rich(
                      key: ValueKey('queue-reply-${e.id}'),
                      TextSpan(
                        style: text.bodySmall,
                        children: [
                          TextSpan(
                            text: '${e.token} ${e.guestName}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: ' · “${e.lastReply}”'),
                          if (suffix(e).isNotEmpty) TextSpan(text: ' · ${suffix(e)}'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
