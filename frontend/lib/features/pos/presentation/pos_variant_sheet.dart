// Size tiles for the POS item sheet (Dec 2026 redesign,
// agents/designer/designs/pos-order-screen/HANDOFF.md). Every product now opens
// the one item sheet (dialogs/modifier_sheet.dart), which shows these tiles when
// the product has more than one size.

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/pos_models.dart';
import 'pos_format.dart';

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
