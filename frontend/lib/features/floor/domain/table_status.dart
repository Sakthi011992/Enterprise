import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/floor_repository.dart';

/// Label, tone and icon for a table status. The tone sets the colour; the
/// icon and label are always shown too, so colour is never the only signal.
class TableStatusStyle {
  const TableStatusStyle(this.label, this.tone, [this.icon = Icons.help_outline]);

  final String label;
  final StatusTone tone;
  final IconData icon;
}

TableStatusStyle tableStatusStyle(String status) => switch (status) {
      TableStatus.free => const TableStatusStyle('Free', StatusTone.success, Icons.check_circle_outline),
      TableStatus.occupied => const TableStatusStyle('Seated', StatusTone.info, Icons.restaurant),
      TableStatus.billPrinted => const TableStatusStyle('Bill printed', StatusTone.warning, Icons.receipt_long_outlined),
      TableStatus.cleaning => const TableStatusStyle('Cleaning', StatusTone.neutral, Icons.cleaning_services_outlined),
      TableStatus.reserved => const TableStatusStyle('Reserved', StatusTone.info, Icons.event_outlined),
      _ => const TableStatusStyle('Unknown', StatusTone.neutral),
    };

/// Shown instead of the status when guests have sat longer than [longStayAfter].
const longStayStyle = TableStatusStyle('Long stay', StatusTone.danger, Icons.alarm);

/// Statuses a manager can set by hand. OCCUPIED and BILL_PRINTED come from orders.
const manualTableStatuses = [TableStatus.free, TableStatus.cleaning, TableStatus.reserved];
