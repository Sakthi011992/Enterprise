import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens "Record batch" ([recipeId] preselects a recipe). Resolves to the
/// recorded batch, or null when closed.
Future<ProdBatch?> showRecordBatchDialog(BuildContext context, {String? recipeId}) =>
    showDialog<ProdBatch>(context: context, builder: (_) => _RecordBatchDialog(recipeId: recipeId));

String _plain(num v) {
  final r = (v * 1000).round() / 1000;
  return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
}

/// "₹180 / kg" for a per-base-unit cost.
String supCostPerUnit(String l10nPer(String amount, String unit), num unitCost, String unit) {
  final parts = supUnitCostParts(unitCost, unit);
  return l10nPer(formatRupees(parts.amount), parts.unit);
}

class _RecordBatchDialog extends ConsumerStatefulWidget {
  const _RecordBatchDialog({this.recipeId});

  final String? recipeId;

  @override
  ConsumerState<_RecordBatchDialog> createState() => _RecordBatchDialogState();
}

class _RecordBatchDialogState extends ConsumerState<_RecordBatchDialog> {
  String? _recipeId;
  String? _locationId;
  final _multiplier = TextEditingController(text: '1');
  final _note = TextEditingController();

  /// Input quantities by stock item id, for the recipe on screen.
  final _inputs = <String, TextEditingController>{};

  /// Inputs the user typed over; they stay put when the multiplier changes.
  final _dirty = <String>{};
  String? _inputsFor;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _recipeId = widget.recipeId;
  }

  @override
  void dispose() {
    _multiplier.dispose();
    _note.dispose();
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  num get _mult => parseQty(_multiplier.text) ?? 0;

  /// (Re)builds the input fields when the recipe changes.
  void _syncInputs(ProdRecipe? recipe) {
    if (recipe == null || _inputsFor == recipe.id) return;
    for (final c in _inputs.values) {
      c.dispose();
    }
    _inputs.clear();
    _dirty.clear();
    for (final line in recipe.lines) {
      _inputs[line.stockItemId] = TextEditingController(text: _plain(line.qtyNum * (_mult <= 0 ? 1 : _mult)));
    }
    _inputsFor = recipe.id;
  }

  void _rescale(ProdRecipe recipe) {
    for (final line in recipe.lines) {
      if (_dirty.contains(line.stockItemId)) continue;
      _inputs[line.stockItemId]?.text = _plain(line.qtyNum * (_mult < 0 ? 0 : _mult));
    }
  }

  Future<void> _record(ProdRecipe recipe, String? locationId) async {
    final l = context.supL10n;
    if (locationId == null) {
      setState(() => _error = l.sup_err_pick_location);
      return;
    }
    if (_mult <= 0) {
      setState(() => _error = l.sup_err_multiplier);
      return;
    }
    final actual = <IndentLineInput>[];
    for (final line in recipe.lines) {
      final q = parseQty(_inputs[line.stockItemId]?.text);
      if (q == null || q < 0) {
        setState(() => _error = l.sup_err_number);
        return;
      }
      actual.add(IndentLineInput(stockItemId: line.stockItemId, qty: qtyWire(q)));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final batch = await ref.read(supplyRepositoryProvider).recordBatch(BatchRequest(
            recipeId: recipe.id,
            locationId: locationId,
            multiplier: qtyWire(_mult),
            inputs: _dirty.isEmpty ? null : actual,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          ));
      if (mounted) Navigator.of(context).pop(batch);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final recipes = ref.watch(prodRecipesProvider).valueOrNull ?? const <ProdRecipe>[];
    final locations = ref.watch(supLocationsProvider).valueOrNull ?? const <SupLocation>[];
    final costItems = ref.watch(supStockItemsProvider(null)).valueOrNull ?? const <SupStockItem>[];
    final recipeId = _recipeId != null && recipes.any((r) => r.id == _recipeId)
        ? _recipeId
        : (recipes.isEmpty ? null : recipes.first.id);
    final locationId = _locationId != null && locations.any((x) => x.id == _locationId)
        ? _locationId
        : (locations.isEmpty ? null : locations.first.id);
    final recipe = recipeId == null ? null : recipes.firstWhere((r) => r.id == recipeId);
    _syncInputs(recipe);

    final preview = recipe == null
        ? null
        : previewBatch(
            recipe: recipe,
            multiplier: _mult,
            qtys: {
              for (final e in _inputs.entries) e.key: parseQty(e.value.text) ?? 0,
            },
            costs: {for (final s in costItems) s.id: s.avgCostNum},
          );

    return PosDialogFrame(
      width: 640,
      title: l.sup_batch_title,
      actions: [
        AppButton(
          key: const ValueKey('sup-batch-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-batch-confirm'),
          label: l.sup_batch_record,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy || recipe == null ? null : () => _record(recipe, locationId),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('sup-batch-recipe'),
            label: l.sup_batch_recipe,
            value: recipeId,
            items: [for (final r in recipes) AppSelectItem(r.id, r.outputName)],
            onChanged: (v) => setState(() => _recipeId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('sup-batch-location'),
            label: l.sup_batch_location,
            value: locationId,
            items: [for (final x in locations) AppSelectItem(x.id, x.name)],
            onChanged: (v) => setState(() => _locationId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('sup-batch-multiplier'),
            label: l.sup_batch_multiplier,
            controller: _multiplier,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {
              if (recipe != null) _rescale(recipe);
            }),
          ),
          if (recipe != null && preview != null) ...[
            SizedBox(height: t.spacing.md),
            Text(l.sup_batch_inputs, style: Theme.of(context).textTheme.titleSmall),
            SizedBox(height: t.spacing.sm),
            for (final line in recipe.lines) ...[
              AppTextField(
                key: ValueKey('sup-batch-input-${line.stockItemId}'),
                label: '${line.name} (${supUnitLabel(line.unit)})',
                controller: _inputs[line.stockItemId],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                helperText: supMoney(
                  preview.lines.firstWhere((p) => p.stockItemId == line.stockItemId).cost.toStringAsFixed(2),
                  paise: true,
                ),
                onChanged: (_) => setState(() => _dirty.add(line.stockItemId)),
              ),
              SizedBox(height: t.spacing.sm),
            ],
            SupCard(
              child: Column(
                children: [
                  SupKeyValue(
                    label: l.sup_batch_output,
                    value: supQty(preview.outputQty, recipe.outputUnit),
                    valueKey: const ValueKey('sup-batch-output'),
                  ),
                  SupKeyValue(
                    label: l.sup_batch_total_cost,
                    value: supMoney(preview.totalCost.toStringAsFixed(2)),
                    valueKey: const ValueKey('sup-batch-cost-total'),
                  ),
                  SupKeyValue(
                    label: l.sup_batch_unit_cost,
                    value: supCostPerUnit(l.sup_cost_per, preview.unitCost, recipe.outputUnit),
                    strong: true,
                    valueKey: const ValueKey('sup-batch-cost-unit'),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: t.spacing.md),
          AppTextField(key: const ValueKey('sup-batch-note'), label: l.sup_note_optional, controller: _note),
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
