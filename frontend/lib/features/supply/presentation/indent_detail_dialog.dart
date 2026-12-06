import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens the read-only detail of an indent.
Future<void> showIndentDetailDialog(BuildContext context, String id) =>
    showDialog<void>(context: context, builder: (_) => _IndentDetailDialog(id: id));

class _IndentDetailDialog extends ConsumerWidget {
  const _IndentDetailDialog({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.supL10n;
    final async = ref.watch(indentDetailProvider(id));
    return PosDialogFrame(
      width: 640,
      title: async.valueOrNull?.number ?? l.sup_detail_title,
      actions: [
        AppButton(
          key: const ValueKey('sup-detail-close'),
          label: l.sup_close,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: SupAsync<Indent>(
        value: async,
        onRetry: () => ref.invalidate(indentDetailProvider(id)),
        builder: (i) => _Body(indent: i),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.indent});

  final Indent indent;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final i = indent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: Alignment.centerLeft, child: IndentStatusBadge(status: i.status)),
        SizedBox(height: t.spacing.sm),
        SupKeyValue(label: l.sup_from, value: i.fromOutletName),
        SupKeyValue(label: l.sup_to, value: i.toOutletName),
        SupKeyValue(label: l.sup_needed_by, value: supShortDate(i.neededBy)),
        if ((i.note ?? '').isNotEmpty) SupKeyValue(label: l.sup_note, value: i.note!),
        if ((i.rejectReason ?? '').isNotEmpty)
          SupKeyValue(label: l.sup_reject_reason, value: i.rejectReason!),
        SizedBox(height: t.spacing.sm),
        for (final line in i.lines) _LineRow(line: line),
        if (i.total != null) ...[
          const Divider(),
          if (i.supplyInvoiceNo != null)
            SupKeyValue(
              label: l.sup_supply_invoice,
              value: i.supplyInvoiceNo!,
              valueKey: const ValueKey('sup-detail-invoice'),
            ),
          SupKeyValue(label: l.sup_subtotal, value: supMoney(i.subtotal)),
          if ((num.tryParse(i.cgst ?? '0') ?? 0) > 0) SupKeyValue(label: l.sup_cgst, value: supMoney(i.cgst)),
          if ((num.tryParse(i.sgst ?? '0') ?? 0) > 0) SupKeyValue(label: l.sup_sgst, value: supMoney(i.sgst)),
          if ((num.tryParse(i.igst ?? '0') ?? 0) > 0) SupKeyValue(label: l.sup_igst, value: supMoney(i.igst)),
          SupKeyValue(
            label: l.sup_total,
            value: supMoney(i.total),
            strong: true,
            valueKey: const ValueKey('sup-detail-total'),
          ),
        ],
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});

  final IndentLine line;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final muted = TextStyle(color: t.color.content.secondary);
    Widget cell(String label, String? wire) => wire == null
        ? const SizedBox.shrink()
        : Text('$label ${supQtyText(wire, line.unit)}', style: muted);
    return Padding(
      key: ValueKey('sup-detail-line-${line.id}'),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: 2,
            children: [
              cell(l.sup_col_requested, line.qtyRequested),
              cell(l.sup_col_approved, line.qtyApproved),
              cell(l.sup_col_dispatched, line.qtyDispatched),
              cell(l.sup_col_received, line.qtyReceived),
              if (line.shortReason != null)
                Text(supReasonLabel(l, line.shortReason!), style: TextStyle(color: t.color.content.danger)),
            ],
          ),
        ],
      ),
    );
  }
}
