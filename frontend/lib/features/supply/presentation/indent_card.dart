import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// One indent as a card: number and status, the other outlet, needed-by date,
/// item count, billing for a franchise, and the actions the caller passes.
class IndentCard extends StatelessWidget {
  const IndentCard({
    super.key,
    required this.indent,
    required this.counterpart,
    this.actions = const [],
    this.onTap,
  });

  final Indent indent;

  /// Name of the other outlet (the supplier in Requests, the requester in
  /// Incoming).
  final String counterpart;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final muted = TextStyle(color: t.color.content.secondary);
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: SupCard(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(t.radius.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: t.spacing.sm,
                  runSpacing: t.spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(indent.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                    IndentStatusBadge(status: indent.status),
                    if (indent.isFranchise) StatusBadge(label: l.sup_franchise_badge, tone: StatusTone.info),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(counterpart, style: Theme.of(context).textTheme.titleSmall),
                SizedBox(height: t.spacing.xs),
                Wrap(
                  spacing: t.spacing.md,
                  runSpacing: t.spacing.xs,
                  children: [
                    Text(l.sup_needed_by_on(supShortDate(indent.neededBy)), style: muted),
                    Text(l.sup_items_count(indent.itemCount), style: muted),
                    if (indent.supplyInvoiceNo != null)
                      Text(l.sup_invoice_no(indent.supplyInvoiceNo!), style: muted),
                    if (indent.total != null) Text(supMoney(indent.total), style: muted),
                  ],
                ),
                if (indent.status == IndentStatus.rejected && (indent.rejectReason ?? '').isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: t.spacing.xs),
                    child: Text(l.sup_rejected_reason(indent.rejectReason!),
                        style: TextStyle(color: t.color.content.danger)),
                  ),
                if (actions.isNotEmpty) ...[
                  SizedBox(height: t.spacing.sm),
                  Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: actions),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
