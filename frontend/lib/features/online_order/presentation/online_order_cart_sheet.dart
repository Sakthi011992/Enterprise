import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../application/online_order_controllers.dart';
import '../data/online_order_models.dart';
import 'online_order_widgets.dart';

/// The cart sheet: lines with steppers, the live quote and "Checkout".
/// Pops `true` when the customer goes on to checkout.
class OrderCartSheet extends ConsumerWidget {
  const OrderCartSheet({super.key, required this.outletCode, required this.menu});

  final String outletCode;
  final OrderMenu menu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(onlineOrderCartProvider(outletCode));
    final ctrl = ref.read(onlineOrderCartProvider(outletCode).notifier);
    final t = context.tokens;
    final l = context.ordL10n;
    final q = cart.quote;
    final delivery = cart.delivery;
    // A pincode problem is fixed in checkout, so it does not block here.
    final blocking = [for (final e in cart.errors) if (e != QuoteErrors.pincode) e];
    final lineErrors = {for (final e in q?.lineErrors ?? const <OrderLineError>[]) e.index: e.code};
    final caption = publicText(context, t.typography.caption, t.color.content.secondary);
    final canGo = cart.lines.isNotEmpty && q != null && !cart.quoting && blocking.isEmpty && lineErrors.isEmpty;

    return Material(
      color: t.color.background.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(t.radius.lg)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(t.spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.ord_cart_title,
                          style: publicText(context, t.typography.title, t.color.content.primary,
                              display: true),
                        ),
                      ),
                      Text(delivery ? l.ord_mode_delivery : l.ord_mode_pickup, style: caption),
                    ],
                  ),
                  SizedBox(height: t.spacing.sm),
                  if (cart.lines.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: t.spacing.lg),
                      child: Text(l.ord_cart_empty, key: const Key('ord-cart-empty'), style: caption),
                    ),
                  for (var i = 0; i < cart.lines.length; i++)
                    Padding(
                      key: Key('ord-line-${cart.lines[i].key}'),
                      padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FoodDot(type: cart.lines[i].foodType),
                          SizedBox(width: t.spacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(cart.lines[i].name,
                                    style: publicText(context, t.typography.body, t.color.content.primary,
                                        weight: FontWeight.w600)),
                                if (cart.lines[i].detail.isNotEmpty)
                                  Text(cart.lines[i].detail, style: caption),
                                Text(ordMoney(cart.lines[i].lineTotal), style: caption),
                                if (lineErrors.containsKey(i))
                                  Text(
                                    l.ord_err_line_unavailable,
                                    key: Key('ord-line-error-${cart.lines[i].key}'),
                                    style: publicText(context, t.typography.caption, t.color.content.danger,
                                        weight: FontWeight.w700),
                                  ),
                              ],
                            ),
                          ),
                          SizedBox(width: t.spacing.sm),
                          OrderStepper(
                            keyPrefix: 'ord-line-${cart.lines[i].key}',
                            value: cart.lines[i].qty,
                            onChanged: (v) => ctrl.setQty(cart.lines[i].key, v),
                          ),
                        ],
                      ),
                    ),
                  if (cart.lines.isNotEmpty) ...[
                    Divider(color: t.color.border.standard),
                    if (q == null && cart.quoteFailed)
                      InlineAlert(
                        key: const Key('ord-quote-failed'),
                        message: l.ord_err_quote_failed,
                        actionLabel: l.ord_retry,
                        onAction: ctrl.retryQuote,
                      )
                    else if (q == null)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
                      )
                    else
                      Opacity(
                        opacity: cart.quoting ? 0.5 : 1,
                        child: Column(
                          children: [
                            OrderAmountRow(
                              label: l.ord_subtotal,
                              amount: ordMoney(q.subtotal),
                              amountKey: const Key('ord-q-subtotal'),
                            ),
                            if (num.parse(q.packaging) > 0)
                              OrderAmountRow(
                                label: l.ord_packaging,
                                amount: ordMoney(q.packaging),
                                amountKey: const Key('ord-q-packaging'),
                              ),
                            if (delivery)
                              OrderAmountRow(
                                label: l.ord_delivery_fee,
                                amount: num.parse(q.deliveryFee) > 0 ? ordMoney(q.deliveryFee) : l.ord_free,
                                amountKey: const Key('ord-q-delivery'),
                              ),
                            OrderAmountRow(
                              label: l.ord_tax,
                              amount: ordMoney(q.tax),
                              amountKey: const Key('ord-q-tax'),
                            ),
                            OrderAmountRow(
                              label: l.ord_total,
                              amount: ordMoney(q.total),
                              strong: true,
                              amountKey: const Key('ord-q-total'),
                            ),
                          ],
                        ),
                      ),
                    for (final e in blocking)
                      Padding(
                        padding: EdgeInsets.only(top: t.spacing.sm),
                        child: InlineAlert(
                          key: Key('ord-err-$e'),
                          message: orderQuoteErrorText(l, e, minOrder: menu.minOrder, pincode: cart.pincode),
                        ),
                      ),
                    if (!menu.open.open)
                      Padding(
                        padding: EdgeInsets.only(top: t.spacing.sm),
                        child: InlineAlert(
                          key: const Key('ord-cart-closed'),
                          message: orderClosedText(l, menu.open),
                          tone: StatusTone.warning,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.lg, t.spacing.sm, t.spacing.lg, t.spacing.lg),
            child: AppButton(
              key: const Key('ord-checkout'),
              label: l.ord_checkout,
              variant: AppButtonVariant.primary,
              loading: cart.quoting && q == null,
              onPressed: canGo && menu.open.open ? () => Navigator.of(context).pop(true) : null,
            ),
          ),
        ],
      ),
    );
  }
}
