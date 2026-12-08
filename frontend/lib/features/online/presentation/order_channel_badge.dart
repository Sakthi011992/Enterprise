import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/online_models.dart';
import 'online_l10n.dart';

/// The platform an aggregator order came from, read from its number (`SWG-4821`, `ZOM-7712`).
String? aggregatorKindOf(String orderNumber) {
  final n = orderNumber.toUpperCase();
  if (n.startsWith('SWG-')) return ChannelKinds.swiggy;
  if (n.startsWith('ZOM-')) return ChannelKinds.zomato;
  return null;
}

/// "Invoice by Swiggy" for an aggregator order paid by the platform (no tax invoice of ours), or null.
String? onlInvoiceBy(BuildContext context, {required String? source, required String orderNumber, required String? invoiceNumber}) {
  if (source != 'AGGREGATOR' || invoiceNumber != null) return null;
  final l = context.onlL10n;
  final kind = aggregatorKindOf(orderNumber);
  return kind == null ? l.onl_orders_invoice_by_platform : l.onl_orders_invoice_by(onlKindLabel(l, kind));
}

/// Channel badge of the orders list: Swiggy, Zomato (or "Delivery app") for AGGREGATOR orders,
/// "Online" for own online orders, nothing for anything else.
class OrderChannelBadge extends StatelessWidget {
  const OrderChannelBadge({super.key, required this.source, required this.orderNumber});

  final String? source;
  final String orderNumber;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    if (source == 'AGGREGATOR') {
      final kind = aggregatorKindOf(orderNumber);
      return StatusBadge(
        label: kind == null ? l.onl_orders_badge_aggregator : onlKindLabel(l, kind),
        tone: kind == null ? StatusTone.info : onlKindTone(kind),
      );
    }
    if (source == 'ONLINE') return StatusBadge(label: l.onl_orders_badge_online, tone: StatusTone.info);
    return const SizedBox.shrink();
  }
}
