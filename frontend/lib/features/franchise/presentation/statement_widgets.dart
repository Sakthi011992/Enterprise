import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../domain/franchise_rules.dart';

/// Status pill of a statement.
class FrStatusBadge extends StatelessWidget {
  const FrStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final (label, tone) = switch (status) {
      FrStatus.draft => (l.sup_fr_status_draft, StatusTone.neutral),
      FrStatus.issued => (l.sup_fr_status_issued, StatusTone.info),
      FrStatus.paid => (l.sup_fr_status_paid, StatusTone.success),
      FrStatus.voided => (l.sup_fr_status_void, StatusTone.danger),
      _ => (status, StatusTone.neutral),
    };
    return StatusBadge(label: label, tone: tone);
  }
}

/// The figures of a statement or a preview, as key-value rows: net sales,
/// royalty, marketing fee, GST and the total. Keys are `<prefix>-net`,
/// `-royalty`, `-marketing`, `-cgst`, `-sgst`, `-igst` and `-total`.
class FrFigures extends StatelessWidget {
  const FrFigures({
    super.key,
    required this.keyPrefix,
    required this.netSales,
    required this.royaltyPercent,
    required this.royaltyAmount,
    required this.marketingPercent,
    required this.marketingAmount,
    required this.gstPercent,
    required this.cgst,
    required this.sgst,
    required this.igst,
    required this.total,
  });

  final String keyPrefix;
  final String netSales;
  final String royaltyPercent;
  final String royaltyAmount;
  final String marketingPercent;
  final String marketingAmount;
  final String gstPercent;
  final String cgst;
  final String sgst;
  final String igst;
  final String total;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final base = (num.tryParse(royaltyAmount) ?? 0) + (num.tryParse(marketingAmount) ?? 0);
    bool has(String v) => (num.tryParse(v) ?? 0) > 0;
    return Column(
      children: [
        SupKeyValue(label: l.sup_fr_net_sales, value: supMoney(netSales), valueKey: ValueKey('$keyPrefix-net')),
        SupKeyValue(
          label: l.sup_fr_royalty(frPercent(royaltyPercent)),
          value: supMoney(royaltyAmount),
          valueKey: ValueKey('$keyPrefix-royalty'),
        ),
        SupKeyValue(
          label: l.sup_fr_marketing(frPercent(marketingPercent)),
          value: supMoney(marketingAmount),
          valueKey: ValueKey('$keyPrefix-marketing'),
        ),
        SupKeyValue(label: l.sup_fr_taxable, value: supMoney(base.toStringAsFixed(2))),
        if (has(cgst))
          SupKeyValue(
            label: l.sup_fr_cgst(frHalfPercent(gstPercent)),
            value: supMoney(cgst),
            valueKey: ValueKey('$keyPrefix-cgst'),
          ),
        if (has(sgst))
          SupKeyValue(
            label: l.sup_fr_sgst(frHalfPercent(gstPercent)),
            value: supMoney(sgst),
            valueKey: ValueKey('$keyPrefix-sgst'),
          ),
        if (has(igst))
          SupKeyValue(
            label: l.sup_fr_igst(frPercent(gstPercent)),
            value: supMoney(igst),
            valueKey: ValueKey('$keyPrefix-igst'),
          ),
        SupKeyValue(
          label: l.sup_total,
          value: supMoney(total),
          strong: true,
          valueKey: ValueKey('$keyPrefix-total'),
        ),
      ],
    );
  }
}
