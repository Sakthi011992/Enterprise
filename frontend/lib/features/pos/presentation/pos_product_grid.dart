import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/pos_models.dart';
import 'pos_product_tile.dart';

/// Product tiles for the POS (Dec 2026 redesign: small 96 px tiles, one tap
/// target each). Products with sizes open the variant sheet from the screen;
/// 86'd products are dimmed and cannot be tapped.
class PosProductGrid extends StatelessWidget {
  const PosProductGrid({
    super.key,
    required this.products,
    required this.combos,
    required this.showCombos,
    required this.onProduct,
    required this.onCombo,
    this.categoryColors = const {},
  });

  final List<PosProduct> products;
  final List<PosCombo> combos;

  /// When true, the grid shows [combos] instead of [products].
  final bool showCombos;
  final ValueChanged<PosProduct> onProduct;
  final ValueChanged<PosCombo> onCombo;

  /// Category id → its colour, for the tile edge.
  final Map<String, Color> categoryColors;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final count = showCombos ? combos.length : products.length;
    if (count == 0) {
      return const EmptyState(
        title: 'Nothing here yet',
        message: 'Try another category or clear the search.',
        icon: Icons.search_off_outlined,
      );
    }
    return GridView.builder(
      padding: EdgeInsets.all(t.spacing.md),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: PosTokens.productTileMaxWidth,
        mainAxisExtent: PosTokens.productTileHeight,
        mainAxisSpacing: t.spacing.sm,
        crossAxisSpacing: t.spacing.sm,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        if (showCombos) {
          final combo = combos[index];
          return PosComboTile(combo: combo, onTap: combo.availableNow ? () => onCombo(combo) : null);
        }
        final product = products[index];
        return PosProductTile(
          key: ValueKey('pos-product-${product.id}'),
          product: product,
          categoryColor: categoryColors[product.categoryId],
          onTap: product.is86 ? null : () => onProduct(product),
        );
      },
    );
  }
}
