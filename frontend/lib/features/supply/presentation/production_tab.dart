import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../domain/supply_rules.dart';
import 'record_batch_dialog.dart';
import 'recipe_editor_dialog.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens "Record batch" and reports the result with a toast.
Future<void> startRecordBatch(BuildContext context, WidgetRef ref, {String? recipeId}) async {
  final batch = await showRecordBatchDialog(context, recipeId: recipeId);
  if (batch == null || !context.mounted) return;
  refreshSupply(ref);
  final l = context.supL10n;
  showAppToast(
    context,
    l.sup_toast_batch(batch.number, supQtyText(batch.outputQty, batch.outputUnit), supMoney(batch.totalCost)),
  );
}

/// Supply > Production: recipes, "Record batch" and the batch history.
class ProductionTab extends ConsumerWidget {
  const ProductionTab({super.key});

  Future<void> _editRecipe(BuildContext context, WidgetRef ref, {ProdRecipe? existing}) async {
    final saved = await showRecipeEditor(context, existing: existing);
    if (saved == true) {
      ref.invalidate(prodRecipesProvider);
      if (context.mounted) showAppToast(context, context.supL10n.sup_toast_recipe_saved);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.supL10n;
    final t = context.tokens;
    final canEdit = can(ref, Perm.supplyProduction, AccessLevel.edit);
    final recipes = ref.watch(prodRecipesProvider);
    final batches = ref.watch(prodBatchesProvider);
    return SupScroll(
      children: [
        Row(
          children: [
            Expanded(child: Text(l.sup_production_hint, style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        if (canEdit)
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              AppButton(
                key: const ValueKey('sup-prod-new-recipe'),
                label: l.sup_recipe_new,
                icon: Icons.add,
                onPressed: () => _editRecipe(context, ref),
              ),
              AppButton(
                key: const ValueKey('sup-prod-record'),
                label: l.sup_batch_record,
                icon: Icons.precision_manufacturing_outlined,
                variant: AppButtonVariant.primary,
                onPressed: () => startRecordBatch(context, ref),
              ),
            ],
          ),
        SupSectionTitle(l.sup_recipes),
        SupAsync<List<ProdRecipe>>(
          value: recipes,
          onRetry: () => ref.invalidate(prodRecipesProvider),
          builder: (rows) {
            if (rows.isEmpty) {
              return EmptyState(
                key: const ValueKey('sup-prod-recipes-empty'),
                title: l.sup_recipes_empty,
                message: l.sup_recipes_empty_hint,
                icon: Icons.menu_book_outlined,
              );
            }
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    key: ValueKey('sup-prod-recipe-${r.id}'),
                    padding: EdgeInsets.only(bottom: t.spacing.sm),
                    child: SupCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(r.outputName, style: Theme.of(context).textTheme.titleSmall),
                          Text(
                            l.sup_recipe_makes(supQty(r.outputQtyNum, r.outputUnit), r.lines.length),
                            style: TextStyle(color: t.color.content.secondary),
                          ),
                          SizedBox(height: t.spacing.xs),
                          Text(
                            [for (final line in r.lines) '${line.name} ${supQty(line.qtyNum, line.unit)}'].join(' · '),
                            style: TextStyle(color: t.color.content.secondary),
                          ),
                          if (canEdit) ...[
                            SizedBox(height: t.spacing.sm),
                            Wrap(
                              spacing: t.spacing.sm,
                              runSpacing: t.spacing.sm,
                              children: [
                                AppButton(
                                  key: ValueKey('sup-prod-make-${r.id}'),
                                  label: l.sup_recipe_make,
                                  size: AppControlSize.sm,
                                  variant: AppButtonVariant.primary,
                                  onPressed: () => startRecordBatch(context, ref, recipeId: r.id),
                                ),
                                AppButton(
                                  key: ValueKey('sup-prod-edit-${r.id}'),
                                  label: l.sup_edit,
                                  size: AppControlSize.sm,
                                  onPressed: () => _editRecipe(context, ref, existing: r),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        SupSectionTitle(l.sup_batches),
        SupAsync<List<ProdBatch>>(
          value: batches,
          onRetry: () => ref.invalidate(prodBatchesProvider),
          builder: (rows) {
            if (rows.isEmpty) {
              return EmptyState(
                key: const ValueKey('sup-prod-batches-empty'),
                title: l.sup_batches_empty,
                icon: Icons.history,
              );
            }
            return Column(
              children: [
                for (final b in rows)
                  Padding(
                    key: ValueKey('sup-prod-batch-${b.id}'),
                    padding: EdgeInsets.only(bottom: t.spacing.sm),
                    child: SupCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: t.spacing.md,
                            runSpacing: t.spacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(b.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(b.outputName, style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(supQtyText(b.outputQty, b.outputUnit)),
                            ],
                          ),
                          SizedBox(height: t.spacing.xs),
                          Wrap(
                            spacing: t.spacing.md,
                            runSpacing: t.spacing.xs,
                            children: [
                              Text(l.sup_batch_cost_line(supMoney(b.totalCost)),
                                  style: TextStyle(color: t.color.content.secondary)),
                              Text(
                                supCostPerUnit(
                                  l.sup_cost_per,
                                  num.tryParse(b.unitCost) ?? 0,
                                  b.outputUnit,
                                ),
                                style: TextStyle(color: t.color.content.secondary),
                              ),
                              if (b.createdByName != null)
                                Text(b.createdByName!, style: TextStyle(color: t.color.content.secondary)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
