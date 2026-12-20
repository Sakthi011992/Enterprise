import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/inventory_models.dart';

/// Badge for `StockItemRow.status` (OK, BELOW_PAR, VARIANCE, EXPIRES, NEGATIVE).
class StockStatusBadge extends StatelessWidget {
  const StockStatusBadge({super.key, required this.status});

  /// Badge for a row: "Out" when nothing is left, else the server status.
  factory StockStatusBadge.forRow(StockItemRow row, {Key? key}) =>
      StockStatusBadge(key: key, status: stockDisplayStatus(row));

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (status) {
      StockStatus.belowPar => ('Below par', StatusTone.warning),
      StockStatus.variance => ('Variance', StatusTone.warning),
      StockStatus.expires => ('Expires soon', StatusTone.warning),
      StockStatus.negative => ('Negative', StatusTone.danger),
      kStockOut => ('Out', StatusTone.danger),
      _ => ('In stock', StatusTone.success),
    };
    return StatusBadge(label: label, tone: tone);
  }
}

/// Display-only status for a row with nothing on hand.
const kStockOut = 'OUT';

/// The status a person sees: negative stock stays "Negative", zero is "Out".
String stockDisplayStatus(StockItemRow row) {
  if (row.status == StockStatus.negative) return row.status;
  if (row.onHandQty <= 0) return kStockOut;
  return row.status;
}
