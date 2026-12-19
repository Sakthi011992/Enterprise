// Variant (size) sheet for the POS order screen, Dec 2026 redesign
// (agents/designer/designs/pos-order-screen/HANDOFF.md): size tiles, quantity,
// seat and one "Add 2 × 60 ml · ₹680" button. Products with modifier groups
// still use the modifier sheet, which also has sizes.

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/pos_models.dart';
import 'pos_format.dart';
import 'pos_widgets.dart';

/// What the sheet returns when staff tap Add.
class VariantSelection {
  const VariantSelection({required this.variant, required this.quantity, this.seat});

  final PosVariant variant;
  final int quantity;

  /// Null when the table has one guest (no seat asked).
  final int? seat;
}

/// Opens the sheet for [product]. [quantity] starts at the qty row's value.
/// Resolves to null when dismissed.
Future<VariantSelection?> showVariantSheet(
  BuildContext context, {
  required PosProduct product,
  required int covers,
  int quantity = 1,
}) {
  return showPosSheet<VariantSelection>(
    context,
    builder: (_) => VariantSheet(product: product, covers: covers, initialQuantity: quantity),
  );
}

class VariantSheet extends StatefulWidget {
  const VariantSheet({
    super.key,
    required this.product,
    required this.covers,
    this.initialQuantity = 1,
  });

  final PosProduct product;
  final int covers;
  final int initialQuantity;

  @override
  State<VariantSheet> createState() => _VariantSheetState();
}

class _VariantSheetState extends State<VariantSheet> {
  late PosVariant? _variant = widget.product.defaultVariant;
  late int _quantity = widget.initialQuantity < 1 ? 1 : widget.initialQuantity;
  int? _seat;

  /// "Add 2 × 60 ml · ₹680". Price shown is the menu price; happy hour and
  /// area pricing are applied by the server on the order.
  String get _addLabel {
    final v = _variant;
    if (v == null) return 'Pick a size';
    return 'Add $_quantity × ${v.name} · ${formatRupees(v.priceValue * _quantity)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final askSeat = widget.covers > 1;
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
            Text(widget.product.name, style: text.titleLarge),
            SizedBox(height: t.spacing.md),
            const PosSectionLabel('Size'),
            PosSizeGrid(
              variants: widget.product.variants,
              selectedId: _variant?.id,
              onSelect: (v) => setState(() => _variant = v),
            ),
            SizedBox(height: t.spacing.md),
            Row(
              children: [
                Expanded(child: Text('Quantity', style: text.labelLarge)),
                PosStepper(value: _quantity, onChanged: (q) => setState(() => _quantity = q)),
              ],
            ),
            if (askSeat) ...[
              SizedBox(height: t.spacing.md),
              const PosSectionLabel('Seat'),
              PosSeatBar(covers: widget.covers, seat: _seat, onSeat: (s) => setState(() => _seat = s)),
            ],
            SizedBox(height: t.spacing.lg),
            AppButton(
              key: const ValueKey('pos-variant-add'),
              label: _addLabel,
              variant: AppButtonVariant.primary,
              onPressed: _variant == null
                  ? null
                  : () => Navigator.of(context).pop(
                        VariantSelection(variant: _variant!, quantity: _quantity, seat: _seat),
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Size tiles in rows: two a row on a phone, up to four on a wide sheet.
class PosSizeGrid extends StatelessWidget {
  const PosSizeGrid({super.key, required this.variants, required this.selectedId, required this.onSelect});

  final List<PosVariant> variants;
  final String? selectedId;
  final ValueChanged<PosVariant> onSelect;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.spacing.sm;
    return LayoutBuilder(
      builder: (context, constraints) {
        // A tile wants about 1.6 × its height in width to fit "Bottle ₹4,800".
        final columns = (constraints.maxWidth / (PosTokens.sizeTile * 1.6)).floor().clamp(2, 4);
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final v in variants)
              SizedBox(
                width: width,
                child: PosSizeTile(variant: v, selected: v.id == selectedId, onTap: () => onSelect(v)),
              ),
          ],
        );
      },
    );
  }
}

/// A 72 px size tile: name and price. Also used by the modifier sheet.
class PosSizeTile extends StatelessWidget {
  const PosSizeTile({super.key, required this.variant, required this.selected, required this.onTap});

  final PosVariant variant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${variant.name}, ${formatWire(variant.price)}',
      excludeSemantics: true,
      child: Material(
        color: selected ? ext.accentSubtle : pos.sunk,
        borderRadius: BorderRadius.circular(t.radius.md),
        child: InkWell(
          key: ValueKey('pos-size-${variant.id}'),
          borderRadius: BorderRadius.circular(t.radius.md),
          onTap: onTap,
          child: Container(
            height: PosTokens.sizeTile,
            padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(
                color: selected ? t.color.border.accent : pos.cardBorder,
                width: selected ? t.borderWidth.thick : t.borderWidth.hairline,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  variant.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge?.copyWith(color: selected ? ext.onAccentSubtle : null),
                ),
                Text(
                  formatWire(variant.price),
                  style: text.bodyMedium?.copyWith(color: selected ? ext.onAccentSubtle : t.color.content.secondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
