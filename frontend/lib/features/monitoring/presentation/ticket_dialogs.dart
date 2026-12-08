import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../subscription/presentation/subscription_format.dart';
import '../data/monitoring_models.dart';
import '../data/monitoring_providers.dart';
import '../data/monitoring_repository.dart';

/// "Raise a ticket with logs": subject and details; the server attaches the last hour of masked
/// events, health and app versions. Resolves to the new ticket, or null when cancelled.
Future<TicketRow?> showRaiseTicketDialog(BuildContext context) =>
    showDialog<TicketRow>(context: context, builder: (_) => const _RaiseDialog());

class _RaiseDialog extends ConsumerStatefulWidget {
  const _RaiseDialog();

  @override
  ConsumerState<_RaiseDialog> createState() => _RaiseDialogState();
}

class _RaiseDialogState extends ConsumerState<_RaiseDialog> {
  final _subject = TextEditingController();
  final _details = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = context.subL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ticket = await ref.read(monitoringRepositoryProvider).createTicket(
            subject: _subject.text.trim(),
            description: _details.text,
            outletId: ref.read(sessionProvider).session?.outlet.id,
          );
      ref.invalidate(ticketsProvider);
      if (mounted) Navigator.of(context).pop(ticket);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = subErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    return AlertDialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      title: Text(l.sub_ticket_title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.sub_ticket_hint),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('mon-ticket-subject'),
              label: l.sub_ticket_subject,
              controller: _subject,
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.sm),
            AppTextField(key: const ValueKey('mon-ticket-desc'), label: l.sub_ticket_details, controller: _details),
            if (_error != null) ...[
              SizedBox(height: t.spacing.sm),
              InlineAlert(key: const ValueKey('mon-ticket-error'), message: _error!),
            ],
          ],
        ),
      ),
      actions: [
        AppButton(
          key: const ValueKey('mon-ticket-cancel'),
          label: l.sub_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('mon-ticket-send'),
          label: l.sub_ticket_send,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: (_busy || _subject.text.trim().isEmpty) ? null : _send,
        ),
      ],
    );
  }
}

/// The tenant's tickets; tap one for its notes.
class TicketsCard extends ConsumerWidget {
  const TicketsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final t = context.tokens;
    final tickets = ref.watch(ticketsProvider);
    return AppCard(
      key: const ValueKey('mon-tickets-card'),
      title: l.sub_tickets_title,
      child: tickets.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 2)),
        error: (e, _) => ErrorState(message: subErrorMessage(l, e), onRetry: () => ref.invalidate(ticketsProvider)),
        data: (rows) => rows.isEmpty
            ? Text(l.sub_tickets_empty)
            : Column(
                children: [
                  for (final r in rows)
                    Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        key: ValueKey('mon-ticket-${r.id}'),
                        dense: true,
                        title: Text('#${r.number} · ${r.subject}'),
                        subtitle: Text('${r.priority} · ${r.status}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showDialog<void>(context: context, builder: (_) => _TicketDetail(id: r.id)),
                      ),
                    ),
                  SizedBox(height: t.spacing.xs),
                ],
              ),
      ),
    );
  }
}

class _TicketDetail extends ConsumerStatefulWidget {
  const _TicketDetail({required this.id});

  final String id;

  @override
  ConsumerState<_TicketDetail> createState() => _TicketDetailState();
}

class _TicketDetailState extends ConsumerState<_TicketDetail> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l = context.subL10n;
    setState(() => _busy = true);
    try {
      await ref.read(monitoringRepositoryProvider).addTicketNote(widget.id, _note.text.trim());
      _note.clear();
      ref.invalidate(ticketDetailProvider(widget.id));
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final detail = ref.watch(ticketDetailProvider(widget.id));
    return AlertDialog(
      backgroundColor: t.color.background.raised,
      surfaceTintColor: Colors.transparent,
      title: Text(detail.valueOrNull == null ? l.sub_tickets_title : '#${detail.value!.number} · ${detail.value!.subject}'),
      content: SizedBox(
        width: 460,
        child: detail.when(
          loading: () => const SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text(subErrorMessage(l, e)),
          data: (ticket) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ticket.description != null) Text(ticket.description!),
              if (ticket.customerMessage != null) ...[
                SizedBox(height: t.spacing.sm),
                InlineAlert(tone: StatusTone.info, message: ticket.customerMessage!),
              ],
              SizedBox(height: t.spacing.sm),
              for (final n in ticket.notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${n.authorKind == 'PLATFORM' ? l.sub_note_support : l.sub_note_you}: ${n.body}',
                      key: ValueKey('mon-note-${n.id}')),
                ),
              SizedBox(height: t.spacing.sm),
              AppTextField(
                key: const ValueKey('mon-note-field'),
                label: l.sub_note_label,
                controller: _note,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ),
      actions: [
        AppButton(label: l.sub_close, variant: AppButtonVariant.ghost, onPressed: () => Navigator.of(context).pop()),
        AppButton(
          key: const ValueKey('mon-note-send'),
          label: l.sub_note_send,
          variant: AppButtonVariant.primary,
          onPressed: (_busy || _note.text.trim().isEmpty) ? null : _add,
        ),
      ],
    );
  }
}
