import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/online_order_models.dart';
import 'online_order_widgets.dart';

/// The sheet for an item with variants or modifier groups. Pops a [CartLine].
/// Each group enforces its min and max; the Add button stays off until every
/// group has at least its minimum.
class OrderItemSheet extends StatefulWidget {
  const OrderItemSheet({super.key, required this.item});

  final OrderItem item;

  @override
  State<OrderItemSheet> createState() => _OrderItemSheetState();
}

class _OrderItemSheetState extends State<OrderItemSheet> {
  OrderVariant? _variant;
  final Map<String, Set<String>> _picked = {};
  int _qty = 1;

  @override
  void initState() {
    super.initState();
    if (widget.item.variants.isNotEmpty) _variant = widget.item.variants.first;
  }

  int _count(OrderModGroup g) => _picked[g.id]?.length ?? 0;

  bool _groupOk(OrderModGroup g) {
    final min = g.min > g.options.length ? g.options.length : g.min;
    return _count(g) >= min && _count(g) <= g.maxPick;
  }

  bool get _valid => widget.item.modifierGroups.every(_groupOk);

  List<OrderModOption> get _chosen => [
        for (final g in widget.item.modifierGroups)
          for (final o in g.options)
            if (_picked[g.id]?.contains(o.id) ?? false) o,
      ];

  num get _unit {
    var u = num.parse(_variant?.price ?? widget.item.price);
    for (final o in _chosen) {
      u += num.parse(o.price);
    }
    return u;
  }

  void _toggle(OrderModGroup g, OrderModOption o) {
    setState(() {
      final set = _picked.putIfAbsent(g.id, () => <String>{});
      if (g.single) {
        if (set.contains(o.id)) {
          // A group that needs one keeps it; an optional one can be cleared.
          if (g.min < 1) set.clear();
        } else {
          set
            ..clear()
            ..add(o.id);
        }
      } else if (set.contains(o.id)) {
        set.remove(o.id);
      } else if (set.length < g.maxPick) {
        set.add(o.id);
      }
    });
  }

  CartLine _line() {
    final chosen = _chosen;
    return CartLine(
      productId: widget.item.productId,
      name: widget.item.name,
      foodType: widget.item.foodType,
      variantId: _variant?.variantId,
      variantName: _variant?.name,
      optionIds: [for (final o in chosen) o.id],
      optionNames: [for (final o in chosen) o.name],
      unitPrice: _unit,
      qty: _qty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.ordL10n;
    final item = widget.item;
    final body = publicText(context, t.typography.body, t.color.content.primary);
    final caption = publicText(context, t.typography.caption, t.color.content.secondary);

    Widget row({
      required Key key,
      required bool on,
      required bool single,
      required String label,
      String? trailing,
      VoidCallback? onTap,
    }) =>
        InkWell(
          key: key,
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.5 : 1,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
              child: Row(
                children: [
                  Icon(
                    single
                        ? (on ? Icons.radio_button_checked : Icons.radio_button_unchecked)
                        : (on ? Icons.check_box : Icons.check_box_outline_blank),
                    color: on ? t.color.background.accent : t.color.content.secondary,
                  ),
                  SizedBox(width: t.spacing.sm),
                  Expanded(child: Text(label, style: body)),
                  if (trailing != null) Text(trailing, style: caption),
                ],
              ),
            ),
          ),
        );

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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      FoodDot(type: item.foodType),
                      SizedBox(width: t.spacing.sm),
                      Expanded(
                        child: Text(
                          item.name,
                          key: const Key('ord-sheet-title'),
                          style: publicText(context, t.typography.title, t.color.content.primary,
                              display: true),
                        ),
                      ),
                    ],
                  ),
                  if (item.description.isNotEmpty) ...[
                    SizedBox(height: t.spacing.xs),
                    Text(item.description, style: caption),
                  ],
                  if (item.variants.isNotEmpty) ...[
                    SizedBox(height: t.spacing.md),
                    Text(l.ord_choose_size,
                        style: publicText(context, t.typography.label, t.color.content.primary,
                            weight: FontWeight.w700)),
                    for (final v in item.variants)
                      row(
                        key: Key('ord-var-${v.variantId}'),
                        on: _variant?.variantId == v.variantId,
                        single: true,
                        label: v.name,
                        trailing: ordMoney(v.price),
                        onTap: () => setState(() => _variant = v),
                      ),
                  ],
                  for (final g in item.modifierGroups) ...[
                    SizedBox(height: t.spacing.md),
                    Wrap(
                      spacing: t.spacing.sm,
                      children: [
                        Text(g.name,
                            key: Key('ord-group-${g.id}'),
                            style: publicText(context, t.typography.label, t.color.content.primary,
                                weight: FontWeight.w700)),
                        Text(
                          g.min > 0 ? l.ord_group_required : l.ord_group_optional,
                          style: caption,
                        ),
                        Text(
                          g.single
                              ? l.ord_pick_one
                              : (g.min > 1
                                  ? l.ord_pick_range(g.min, g.maxPick)
                                  : l.ord_pick_up_to(g.maxPick)),
                          key: Key('ord-group-hint-${g.id}'),
                          style: caption,
                        ),
                      ],
                    ),
                    for (final o in g.options)
                      row(
                        key: Key('ord-opt-${o.id}'),
                        on: _picked[g.id]?.contains(o.id) ?? false,
                        single: g.single,
                        label: o.name,
                        trailing: num.parse(o.price) > 0 ? '+${ordMoney(o.price)}' : null,
                        // At the maximum only the picked ones can still be tapped.
                        onTap: (!g.single &&
                                _count(g) >= g.maxPick &&
                                !(_picked[g.id]?.contains(o.id) ?? false))
                            ? null
                            : () => _toggle(g, o),
                      ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.lg, t.spacing.sm, t.spacing.lg, t.spacing.lg),
            child: Row(
              children: [
                OrderStepper(
                  keyPrefix: 'ord-sheet-qty',
                  value: _qty,
                  min: 1,
                  onChanged: (v) => setState(() => _qty = v),
                ),
                SizedBox(width: t.spacing.md),
                Expanded(
                  child: AppButton(
                    key: const Key('ord-sheet-add'),
                    label: l.ord_add_for(ordMoney(_unit * _qty)),
                    variant: AppButtonVariant.primary,
                    onPressed: _valid ? () => Navigator.of(context).pop(_line()) : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
