import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/queue_models.dart';
import '../data/queue_providers.dart';
import 'queue_l10n.dart';

AlertDialog _dialog(
  BuildContext context, {
  required String title,
  required Widget content,
  required List<Widget> actions,
}) {
  final t = context.tokens;
  return AlertDialog(
    backgroundColor: t.color.background.raised,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(t.radius.lg),
      side: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline),
    ),
    title: Text(title, style: Theme.of(context).textTheme.titleLarge),
    content: SizedBox(width: 420, child: content),
    actions: actions,
  );
}

Widget _loadingOrError(AsyncValue<Object?> value, VoidCallback retry) {
  if (value.hasError) {
    return Builder(
      builder: (context) => ErrorState(
        message: queueErrorMessage(context.queueL10n, value.error!),
        onRetry: retry,
      ),
    );
  }
  return const Padding(
    padding: EdgeInsets.all(24),
    child: Center(child: CircularProgressIndicator()),
  );
}

// --- seat --------------------------------------------------------------------

/// Free tables that fit [entry], best first: the suggested table, then the
/// preferred area, then the smallest table that fits. Pure, so tests can call it.
List<QueueTable> seatChoices(
  QueueEntry entry,
  List<QueueTable> tables, {
  String? suggestedTableId,
}) {
  final fits = [
    for (final t in tables)
      if (t.isFree && t.seats >= entry.partySize) t,
  ];
  int rank(QueueTable t) {
    if (t.id == suggestedTableId) return 0;
    if (entry.area != null && t.areaId == entry.area!.id) return 1;
    return 2;
  }

  fits.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final bySeats = a.seats.compareTo(b.seats);
    return bySeats != 0 ? bySeats : a.name.compareTo(b.name);
  });
  return fits;
}

/// Seat dialog: FREE tables that fit the party, the suggested one first and
/// selected. Resolves to the chosen table id, or null.
Future<String?> showSeatDialog(
  BuildContext context, {
  required QueueEntry entry,
  String? suggestedTableId,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SeatDialog(entry: entry, suggestedTableId: suggestedTableId),
    );

class _SeatDialog extends ConsumerStatefulWidget {
  const _SeatDialog({required this.entry, this.suggestedTableId});

  final QueueEntry entry;
  final String? suggestedTableId;

  @override
  ConsumerState<_SeatDialog> createState() => _SeatDialogState();
}

class _SeatDialogState extends ConsumerState<_SeatDialog> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final l = context.queueL10n;
    final t = context.tokens;
    final tables = ref.watch(queueTablesProvider);
    final suggested = widget.suggestedTableId ??
        ref
            .watch(queueSuggestionsProvider)
            .valueOrNull
            ?.where((s) => s.entry.id == widget.entry.id)
            .map((s) => s.table.id)
            .firstOrNull;
    final choices = tables.valueOrNull == null
        ? const <QueueTable>[]
        : seatChoices(widget.entry, tables.value!, suggestedTableId: suggested);
    final selected = _picked ?? (choices.isEmpty ? null : choices.first.id);

    final Widget body;
    if (!tables.hasValue) {
      body = _loadingOrError(tables, () => ref.invalidate(queueTablesProvider));
    } else if (choices.isEmpty) {
      body = Text(l.queue_seat_none(widget.entry.partySize), key: const ValueKey('seat-none'));
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.queue_seat_hint(widget.entry.partySize),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final table in choices)
                    InkWell(
                      key: ValueKey('seat-table-${table.id}'),
                      borderRadius: BorderRadius.circular(t.radius.md),
                      onTap: () => setState(() => _picked = table.id),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
                        child: Row(
                          children: [
                            Icon(
                              selected == table.id
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: selected == table.id
                                  ? t.color.background.accent
                                  : t.color.content.muted,
                            ),
                            SizedBox(width: t.spacing.sm),
                            Expanded(
                              child: Text(
                                l.queue_seat_table_line(
                                    table.name, table.seats, table.areaName ?? '—'),
                              ),
                            ),
                            if (table.id == suggested)
                              StatusBadge(
                                label: l.queue_seat_suggested,
                                tone: StatusTone.info,
                              ),
                          ],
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

    return _dialog(
      context,
      title: l.queue_seat_title(widget.entry.token, widget.entry.guestName),
      content: body,
      actions: [
        AppButton(
          label: l.queue_close,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('seat-confirm'),
          label: l.queue_seat_confirm,
          variant: AppButtonVariant.primary,
          onPressed: selected == null ? null : () => Navigator.of(context).pop(selected),
        ),
      ],
    );
  }
}

// --- pick another ------------------------------------------------------------

/// Parties waiting that fit [suggestion]'s table, oldest first.
List<QueueEntry> pickAnotherChoices(QueueSuggestion suggestion, Iterable<QueueEntry> active) => [
      for (final e in active)
        if (e.isWaiting && e.partySize <= suggestion.table.seats) e,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

/// "Pick another": choose a different waiting party for the free table.
/// Resolves to the entry to call.
Future<QueueEntry?> showPickAnotherDialog(
  BuildContext context, {
  required QueueSuggestion suggestion,
}) =>
    showDialog<QueueEntry>(
      context: context,
      builder: (_) => _PickAnotherDialog(suggestion: suggestion),
    );

class _PickAnotherDialog extends ConsumerWidget {
  const _PickAnotherDialog({required this.suggestion});

  final QueueSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.queueL10n;
    final active = ref.watch(queueEntriesProvider(QueueFilters.active));
    final rows = pickAnotherChoices(suggestion, active.valueOrNull ?? const []);
    final table = suggestion.table;
    return _dialog(
      context,
      title: l.queue_pick_title(table.name),
      content: !active.hasValue
          ? _loadingOrError(active, () => ref.invalidate(queueEntriesProvider))
          : rows.isEmpty
              ? Text(l.queue_pick_none)
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final e in rows)
                        ListTile(
                          key: ValueKey('pick-${e.id}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text('${e.token} · ${e.guestName}'),
                          subtitle: Text([
                            l.queue_guests(e.partySize),
                            queueAreaLabel(l, e.area),
                            l.queue_match_waited(e.waitedMinutes),
                          ].join(' · ')),
                          onTap: () => Navigator.of(context).pop(e),
                        ),
                    ],
                  ),
                ),
      actions: [
        AppButton(
          label: l.queue_close,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

// --- link tab ----------------------------------------------------------------

/// Link-tab picker: OPEN bar tabs that are not on a table and not yet linked
/// to another party. Resolves to the tab id.
Future<String?> showLinkTabDialog(BuildContext context, {required QueueEntry entry}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _LinkTabDialog(entry: entry),
    );

class _LinkTabDialog extends ConsumerWidget {
  const _LinkTabDialog({required this.entry});

  final QueueEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.queueL10n;
    final tabs = ref.watch(queueLinkableTabsProvider);
    final active = ref.watch(queueEntriesProvider(QueueFilters.active)).valueOrNull ?? const [];
    final taken = {
      for (final e in active)
        if (e.id != entry.id && e.tab != null) e.tab!.id,
    };
    final rows = [
      for (final tab in tabs.valueOrNull ?? const []) if (!taken.contains(tab.id)) tab,
    ];
    return _dialog(
      context,
      title: l.queue_link_title(entry.token, entry.guestName),
      content: !tabs.hasValue
          ? _loadingOrError(tabs, () => ref.invalidate(queueLinkableTabsProvider))
          : rows.isEmpty
              ? Text(l.queue_link_none, key: const ValueKey('link-none'))
              : SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final tab in rows)
                        ListTile(
                          key: ValueKey('link-tab-${tab.id}'),
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.local_bar_outlined),
                          title: Text('${tab.number} · ${tab.guestName}'),
                          subtitle: Text(
                            '${l.queue_tab_items(tab.itemCount)} · ${formatWire(tab.spent)}',
                          ),
                          onTap: () => Navigator.of(context).pop(tab.id),
                        ),
                    ],
                  ),
                ),
      actions: [
        AppButton(
          label: l.queue_close,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

// --- messages ----------------------------------------------------------------

/// The message log of one entry in a bottom sheet (VIEW is enough).
Future<void> showQueueMessagesSheet(BuildContext context, {required QueueEntry entry}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tokens.color.background.raised,
      builder: (_) => _MessagesSheet(entry: entry),
    );

class _MessagesSheet extends ConsumerWidget {
  const _MessagesSheet({required this.entry});

  final QueueEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.queueL10n;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final messages = ref.watch(queueMessagesProvider(entry.id));
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.queue_messages_title(entry.token, entry.guestName), style: text.titleLarge),
              SizedBox(height: t.spacing.sm),
              Flexible(
                child: messages.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => ErrorState(
                    message: queueErrorMessage(l, e),
                    onRetry: () => ref.invalidate(queueMessagesProvider(entry.id)),
                  ),
                  data: (rows) => rows.isEmpty
                      ? Padding(
                          padding: EdgeInsets.all(t.spacing.lg),
                          child: Text(l.queue_messages_empty, textAlign: TextAlign.center),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: rows.length,
                          separatorBuilder: (_, __) => Divider(color: t.color.border.subtle),
                          itemBuilder: (context, i) {
                            final m = rows[i];
                            return Column(
                              key: ValueKey('queue-message-${m.id}'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    m.isIncoming ? l.queue_msg_from_guest : l.queue_msg_to_guest,
                                    if (!m.isIncoming) queueMessageStatusLabel(l, m.status),
                                    if (m.channel == QueueChannels.sms) l.queue_msg_channel_sms,
                                    formatClock(m.createdAt.toLocal()),
                                  ].join(' · '),
                                  style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                                ),
                                SizedBox(height: t.spacing.xs),
                                Text(m.body, style: text.bodyMedium),
                              ],
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
