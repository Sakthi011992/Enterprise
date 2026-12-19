// Line panel for the POS order screen, Dec 2026 redesign
// (agents/designer/designs/pos-order-screen/HANDOFF.md): tapping a ticket line
// opens one panel with quantity, seat, note, discount, void and repeat,
// instead of + / − buttons on every line and separate dialogs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/pos_models.dart';
import 'pos_format.dart';
import 'pos_order_controller.dart';
import 'pos_widgets.dart';

/// Opens the panel for [itemId] on [orderId]. [onDiscount] and [onVoid] open
/// the screen's existing discount and void dialogs (they handle approvals).
Future<void> showLinePanel(
  BuildContext context, {
  required String orderId,
  required String itemId,
  required VoidCallback onDiscount,
  required VoidCallback onVoid,
}) {
  return showPosSheet<void>(
    context,
    maxWidth: 480,
    builder: (_) => PosLinePanel(
      orderId: orderId,
      itemId: itemId,
      onDiscount: onDiscount,
      onVoid: onVoid,
    ),
  );
}

class PosLinePanel extends ConsumerStatefulWidget {
  const PosLinePanel({
    super.key,
    required this.orderId,
    required this.itemId,
    required this.onDiscount,
    required this.onVoid,
  });

  final String orderId;
  final String itemId;
  final VoidCallback onDiscount;
  final VoidCallback onVoid;

  @override
  ConsumerState<PosLinePanel> createState() => _PosLinePanelState();
}

class _PosLinePanelState extends ConsumerState<PosLinePanel> {
  final _note = TextEditingController();
  bool _noteLoaded = false;

  PosOrderController get _ctrl => ref.read(posOrderProvider(widget.orderId).notifier);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final state = ref.watch(posOrderProvider(widget.orderId));
    final order = state.order;
    OrderItemView? item;
    for (final i in order?.items ?? const <OrderItemView>[]) {
      if (i.id == widget.itemId) item = i;
    }
    // The line was removed or voided (here or on another till): nothing to edit.
    if (order == null || item == null || item.isVoided) {
      return Padding(
        padding: EdgeInsets.all(t.spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('This line is no longer on the order.', style: text.bodyMedium),
            SizedBox(height: t.spacing.md),
            AppButton(label: 'Close', onPressed: _close),
          ],
        ),
      );
    }
    final line = item;
    if (!_noteLoaded) {
      _note.text = line.note ?? '';
      _noteLoaded = true;
    }

    final canEdit = can(ref, Perm.salesOrdersTake, AccessLevel.edit) && order.isOpen && !order.isPaid;
    final canDiscount = can(ref, Perm.salesDiscountGive, AccessLevel.request) && canEdit;
    final canVoid = can(ref, Perm.salesVoid, AccessLevel.request) && canEdit;
    // Only NEW lines can change; sent lines are already on a KOT/BOT and need a void.
    final editable = canEdit && line.isNew;
    final busy = state.busy;
    final details = [
      if (line.variantName != null && line.variantName!.isNotEmpty) line.variantName!,
      if (line.modifierSummary.isNotEmpty) line.modifierSummary,
    ];

    return Padding(
      padding: EdgeInsets.only(
        left: t.spacing.lg,
        right: t.spacing.lg,
        top: t.spacing.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + t.spacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.name, style: text.titleLarge),
                      if (details.isNotEmpty) Text(details.join(' · '), style: text.bodySmall),
                    ],
                  ),
                ),
                Text(formatWire(line.total), style: text.titleLarge),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            Align(alignment: Alignment.centerLeft, child: LineStatusBadge(item: line, held: order.isHeld)),
            SizedBox(height: t.spacing.md),
            if (!line.isNew)
              Padding(
                padding: EdgeInsets.only(bottom: t.spacing.md),
                child: InlineAlert(
                  message: 'Already sent to the ${line.station?.toLowerCase() ?? 'kitchen'}. '
                      'To change it, void it and add it again.',
                  tone: StatusTone.info,
                ),
              ),
            if (editable) ...[
              Row(
                children: [
                  Expanded(child: Text('Quantity', style: text.labelLarge)),
                  PosStepper(
                    value: line.quantity,
                    onChanged: busy ? null : (q) => _ctrl.setQuantity(line, q),
                  ),
                ],
              ),
              if (order.covers > 1) ...[
                SizedBox(height: t.spacing.md),
                const PosSectionLabel('Seat'),
                PosSeatBar(
                  covers: order.covers,
                  seat: line.seat,
                  onSeat: (s) {
                    if (!busy && s != line.seat) _ctrl.setSeat(line, s);
                  },
                ),
              ],
              SizedBox(height: t.spacing.md),
              AppTextField(
                key: const ValueKey('pos-line-note'),
                label: 'Note for the kitchen or bar',
                controller: _note,
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(height: t.spacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: AppButton(
                  key: const ValueKey('pos-line-save-note'),
                  label: 'Save note',
                  variant: AppButtonVariant.ghost,
                  onPressed: busy || _note.text.trim() == (line.note ?? '').trim()
                      ? null
                      : () => _ctrl.setNote(line, _note.text),
                ),
              ),
            ],
            SizedBox(height: t.spacing.md),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                if (canEdit)
                  AppButton(
                    key: const ValueKey('pos-line-repeat'),
                    label: 'Repeat',
                    icon: Icons.replay,
                    onPressed: busy
                        ? null
                        : () {
                            _ctrl.repeatLine(line);
                            _close();
                          },
                  ),
                if (canDiscount && line.isNew)
                  AppButton(
                    label: 'Discount',
                    icon: Icons.percent,
                    onPressed: busy
                        ? null
                        : () {
                            _close();
                            widget.onDiscount();
                          },
                  ),
                // A NEW line is simply removed; a sent line goes through the void
                // dialog, which asks for a reason and, when needed, a manager.
                if (editable)
                  AppButton(
                    key: const ValueKey('pos-line-remove'),
                    label: 'Remove',
                    icon: Icons.delete_outline,
                    variant: AppButtonVariant.danger,
                    onPressed: busy
                        ? null
                        : () {
                            _ctrl.setQuantity(line, 0);
                            _close();
                          },
                  )
                else if (canVoid && line.isSent)
                  AppButton(
                    key: const ValueKey('pos-line-void'),
                    label: 'Void',
                    icon: Icons.block,
                    variant: AppButtonVariant.danger,
                    onPressed: busy
                        ? null
                        : () {
                            _close();
                            widget.onVoid();
                          },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Status of a ticket line as a badge with an icon: Sent, Served, New or Held.
class LineStatusBadge extends StatelessWidget {
  const LineStatusBadge({super.key, required this.item, required this.held});

  final OrderItemView item;

  /// The whole order is on hold: NEW lines show "Held" instead of "New".
  final bool held;

  @override
  Widget build(BuildContext context) {
    if (item.status == ItemStatuses.served) {
      return const StatusBadge(label: 'Served', tone: StatusTone.success);
    }
    if (item.isSent) {
      return StatusBadge(label: item.ticketKind == 'BOT' ? 'BOT sent' : 'KOT sent', tone: StatusTone.success);
    }
    if (held) return const StatusBadge(label: 'Held', tone: StatusTone.warning);
    return const StatusBadge(label: 'New', tone: StatusTone.info);
  }
}
