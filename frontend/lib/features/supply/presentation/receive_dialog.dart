import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_repository.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens "Receive" for a dispatched [indent] (loaded with its lines). Resolves
/// to the received indent, or null when closed.
Future<Indent?> showReceiveDialog(BuildContext context, Indent indent) =>
    showDialog<Indent>(context: context, builder: (_) => _ReceiveDialog(indent: indent));

class _Row {
  _Row(this.line) : qty = TextEditingController(text: _plain(line.dispatchedNum));

  final IndentLine line;
  final TextEditingController qty;
  String? reason;

  static String _plain(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  bool get isShort {
    final q = parseQty(qty.text);
    return q != null && q >= 0 && q < line.dispatchedNum;
  }
}

class _ReceiveDialog extends ConsumerStatefulWidget {
  const _ReceiveDialog({required this.indent});

  final Indent indent;

  @override
  ConsumerState<_ReceiveDialog> createState() => _ReceiveDialogState();
}

class _ReceiveDialogState extends ConsumerState<_ReceiveDialog> {
  late final List<_Row> _rows = [for (final l in widget.indent.lines) _Row(l)];
  bool _checked = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final r in _rows) {
      r.qty.dispose();
    }
    super.dispose();
  }

  ReceiptProblem? _problem(_Row r) => receiptProblem(
        dispatched: r.line.dispatchedNum,
        qtyText: r.qty.text,
        reason: r.reason,
      );

  String? _problemText(_Row r) {
    if (!_checked) return null;
    final l = context.supL10n;
    return switch (_problem(r)) {
      ReceiptProblem.notANumber => l.sup_err_number,
      ReceiptProblem.overDispatched => l.sup_err_over_dispatched,
      // The reason select carries this one.
      ReceiptProblem.reasonRequired => null,
      null => null,
    };
  }

  Future<void> _confirm() async {
    final l = context.supL10n;
    setState(() {
      _checked = true;
      _error = null;
    });
    if (_rows.any((r) => _problem(r) != null)) return;
    setState(() => _busy = true);
    try {
      final received = await ref.read(supplyRepositoryProvider).receive(widget.indent.id, [
        for (final r in _rows)
          ReceiveLineInput(
            lineId: r.line.id,
            qtyReceived: qtyWire(parseQty(r.qty.text)!),
            shortReason: r.isShort ? r.reason : null,
          ),
      ]);
      if (mounted) Navigator.of(context).pop(received);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 600,
      title: l.sup_receive_title(widget.indent.number),
      subtitle: widget.indent.isFranchise ? l.sup_receive_franchise_hint : l.sup_receive_hint,
      actions: [
        AppButton(
          key: const ValueKey('sup-recv-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-recv-confirm'),
          label: l.sup_confirm_receipt,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in _rows) ...[
            Text(r.line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              l.sup_sent_qty(supQty(r.line.dispatchedNum, r.line.unit)),
              style: TextStyle(color: t.color.content.secondary),
            ),
            SizedBox(height: t.spacing.xs),
            AppTextField(
              key: ValueKey('sup-recv-qty-${r.line.id}'),
              label: l.sup_received_qty(supUnitLabel(r.line.unit)),
              controller: r.qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              errorText: _problemText(r),
              onChanged: (_) => setState(() {}),
            ),
            if (r.isShort) ...[
              SizedBox(height: t.spacing.sm),
              AppSelect<String>(
                key: ValueKey('sup-recv-reason-${r.line.id}'),
                label: l.sup_short_reason,
                value: r.reason,
                errorText: _checked && _problem(r) == ReceiptProblem.reasonRequired ? l.sup_err_pick_reason : null,
                items: [for (final x in supShortReasons) AppSelectItem(x, supReasonLabel(l, x))],
                onChanged: (v) => setState(() => r.reason = v),
              ),
            ],
            SizedBox(height: t.spacing.md),
          ],
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
