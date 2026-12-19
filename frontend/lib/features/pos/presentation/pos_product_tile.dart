// Product and combo tiles for the POS order screen (Dec 2026 redesign,
// agents/designer/designs/pos-order-screen/HANDOFF.md). One tap target per
// tile; sizes open the variant sheet instead of showing chips on the tile.

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/pos_models.dart';
import 'pos_format.dart';

/// One product on the order screen: veg mark, name, price ("from ₹180" when it
/// has sizes), a "3 sizes ›" tag, and the category colour on the left edge.
/// An 86'd product is dimmed, shows a no-entry icon and cannot be tapped.
class PosProductTile extends StatelessWidget {
  const PosProductTile({
    super.key,
    required this.product,
    this.categoryColor,
    this.onTap,
  });

  final PosProduct product;

  /// The category's own colour (menu data), or null for none.
  final Color? categoryColor;

  /// Null when the tile cannot be used (86'd).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final out = product.is86;
    final sizes = product.variants.length;
    final hasSizes = sizes > 1;
    final price = hasSizes ? product.fromPriceValue : (product.defaultVariant?.priceValue ?? product.priceValue);
    final priceText = formatRupees(price);
    final muted = t.color.content.muted;

    return Semantics(
      button: !out,
      enabled: !out,
      label: [
        product.name,
        hasSizes ? 'from $priceText, $sizes sizes' : priceText,
        if (out) 'out of stock',
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: PosTokens.productTileHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Category colour edge: lets staff find "the green ones" at a glance.
                Container(
                  width: PosTokens.categoryEdge,
                  color: out ? muted : (categoryColor ?? t.color.border.strong),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(t.spacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (product.foodType != null) ...[
                              Padding(
                                padding: EdgeInsets.only(top: t.spacing.xs / 2),
                                child: FoodTypeMark(foodType: product.foodType!),
                              ),
                              SizedBox(width: t.spacing.xs),
                            ],
                            Expanded(
                              child: Text(
                                product.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge?.copyWith(color: out ? muted : null),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                hasSizes ? 'from $priceText' : priceText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge?.copyWith(color: out ? muted : null),
                              ),
                            ),
                            if (out)
                              const _TileTag(icon: Icons.block, label: '86', tone: StatusTone.danger)
                            else if (hasSizes)
                              _TileTag(label: '$sizes sizes ›', tone: StatusTone.info),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A combo or bucket on the order screen. Same size as a product tile.
class PosComboTile extends StatelessWidget {
  const PosComboTile({super.key, required this.combo, this.onTap});

  final PosCombo combo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final available = combo.availableNow;
    return Material(
      color: pos.card,
      borderRadius: BorderRadius.circular(t.radius.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: PosTokens.productTileHeight,
          padding: EdgeInsets.all(t.spacing.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(t.radius.md),
            border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                combo.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.labelLarge?.copyWith(color: available ? null : t.color.content.muted),
              ),
              const Spacer(),
              Text(
                available ? formatWire(combo.price) : 'Not available now',
                style: available ? text.labelLarge : text.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The square veg / non-veg / egg mark Indian menus use (a dot in a square).
class FoodTypeMark extends StatelessWidget {
  const FoodTypeMark({super.key, required this.foodType});

  /// `VEG`, `NON_VEG` or `EGG`.
  final String foodType;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final color = switch (foodType) {
      'VEG' => ext.statusGreen,
      'EGG' => ext.statusAmber,
      _ => ext.statusRed,
    };
    final label = switch (foodType) {
      'VEG' => 'Veg',
      'EGG' => 'Contains egg',
      _ => 'Non-veg',
    };
    return Tooltip(
      message: label,
      child: Container(
        width: PosTokens.foodMark,
        height: PosTokens.foodMark,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: color, width: t.borderWidth.thick),
          borderRadius: BorderRadius.circular(t.radius.none),
        ),
        child: Container(
          width: PosTokens.foodMark / 2,
          height: PosTokens.foodMark / 2,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// Small tag in the corner of a tile ("3 sizes ›", "86").
class _TileTag extends StatelessWidget {
  const _TileTag({required this.label, required this.tone, this.icon});

  final String label;
  final StatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colors = toneColorsOf(context, tone);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.xs + t.spacing.xs / 2, vertical: t.spacing.xs / 2),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(t.radius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: t.typography.caption.size, color: colors.foreground),
            SizedBox(width: t.spacing.xs / 2),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.foreground),
          ),
        ],
      ),
    );
  }
}
