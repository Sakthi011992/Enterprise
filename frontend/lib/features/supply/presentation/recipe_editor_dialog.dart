import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens the production recipe editor ([existing] edits, null creates).
/// Resolves to true when a recipe was saved or removed.
Future<bool?> showRecipeEditor(BuildContext context, {ProdRecipe? existing}) =>
    showDialog<bool>(context: context, builder: (_) => _RecipeEditor(existing: existing));

class _RLine {
  _RLine({this.itemId, String qty = ''}) : qty = TextEditingController(text: qty);

  String? itemId;
  final TextEditingController qty;
}

String _plain(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

class _RecipeEditor extends ConsumerStatefulWidget {
  const _RecipeEditor({this.existing});

  final ProdRecipe? existing;

  @override
  ConsumerState<_RecipeEditor> createState() => _RecipeEditorState();
}

class _RecipeEditorState extends ConsumerState<_RecipeEditor> {
  String? _outputId;
  final _outputQty = TextEditingController();
  final _note = TextEditingController();
  final _lines = <_RLine>[];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _outputId = ex.outputStockItemId;
      _outputQty.text = _plain(ex.outputQtyNum);
      _note.text = ex.note ?? '';
      for (final l in ex.lines) {
        _lines.add(_RLine(itemId: l.stockItemId, qty: _plain(l.qtyNum)));
      }
    }
    if (_lines.isEmpty) _lines.add(_RLine());
  }

  @override
  void dispose() {
    _outputQty.dispose();
    _note.dispose();
    for (final l in _lines) {
      l.qty.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.supL10n;
    final out = parseQty(_outputQty.text);
    if (_outputId == null) {
      setState(() => _error = l.sup_err_pick_output);
      return;
    }
    if (out == null || out <= 0) {
      setState(() => _error = l.sup_err_output_qty);
      return;
    }
    final lines = <IndentLineInput>[];
    final seen = <String>{};
    for (final line in _lines) {
      final q = parseQty(line.qty.text);
      if (line.itemId == null && line.qty.text.trim().isEmpty) continue;
      if (line.itemId == null || q == null || q <= 0) {
        setState(() => _error = l.sup_err_line_incomplete);
        return;
      }
      if (line.itemId == _outputId || !seen.add(line.itemId!)) {
        setState(() => _error = l.sup_err_duplicate_item);
        return;
      }
      lines.add(IndentLineInput(stockItemId: line.itemId!, qty: qtyWire(q)));
    }
    if (lines.isEmpty) {
      setState(() => _error = l.sup_err_no_inputs);
      return;
    }
    final input = RecipeInput(
      outputStockItemId: _outputId!,
      outputQty: qtyWire(out),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      lines: lines,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(supplyRepositoryProvider);
    try {
      if (widget.existing == null) {
        await repo.createRecipe(input);
      } else {
        await repo.updateRecipe(widget.existing!.id, input);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final l = context.supL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.sup_recipe_remove_title,
      message: l.sup_recipe_remove_message,
      confirmLabel: l.sup_recipe_remove_confirm,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(supplyRepositoryProvider).deleteRecipe(widget.existing!.id);
      if (mounted) Navigator.of(context).pop(true);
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
    final items = [
      for (final s in ref.watch(supStockItemsProvider(null)).valueOrNull ?? const <SupStockItem>[])
        if (!s.isLiquor) s,
    ];
    final byId = {for (final s in items) s.id: s};
    // Keep an item that is no longer in the list selectable.
    final ex = widget.existing;
    if (ex != null) {
      byId.putIfAbsent(
        ex.outputStockItemId,
        () => SupStockItem(id: ex.outputStockItemId, name: ex.outputName, unit: ex.outputUnit),
      );
      for (final line in ex.lines) {
        byId.putIfAbsent(line.stockItemId, () => SupStockItem(id: line.stockItemId, name: line.name, unit: line.unit));
      }
    }
    String unitOf(String? id) => id == null ? '' : supUnitLabel(byId[id]?.unit ?? 'PC');
    return PosDialogFrame(
      width: 640,
      title: ex == null ? l.sup_recipe_new_title : l.sup_recipe_edit_title,
      actions: [
        if (ex != null)
          AppButton(
            key: const ValueKey('sup-rec-delete'),
            label: l.sup_recipe_remove,
            variant: AppButtonVariant.danger,
            onPressed: _busy ? null : _delete,
          ),
        AppButton(
          key: const ValueKey('sup-rec-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('sup-rec-save'),
          label: l.sup_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('sup-rec-output'),
            label: l.sup_recipe_output,
            value: _outputId,
            items: [for (final s in byId.values) AppSelectItem(s.id, s.name)],
            onChanged: (v) => setState(() => _outputId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('sup-rec-output-qty'),
            label: l.sup_recipe_output_qty(unitOf(_outputId)),
            controller: _outputQty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          SizedBox(height: t.spacing.md),
          Text(l.sup_recipe_inputs, style: Theme.of(context).textTheme.titleSmall),
          SizedBox(height: t.spacing.sm),
          for (var i = 0; i < _lines.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSelect<String>(
                        key: ValueKey('sup-rec-line-item-$i'),
                        label: l.sup_item_n(i + 1),
                        value: _lines[i].itemId,
                        items: [for (final s in byId.values) AppSelectItem(s.id, s.name)],
                        onChanged: (v) => setState(() => _lines[i].itemId = v),
                      ),
                      SizedBox(height: t.spacing.xs),
                      AppTextField(
                        key: ValueKey('sup-rec-line-qty-$i'),
                        label: l.sup_qty_label(unitOf(_lines[i].itemId)),
                        controller: _lines[i].qty,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      ),
                    ],
                  ),
                ),
                AppIconButton(
                  key: ValueKey('sup-rec-line-remove-$i'),
                  icon: Icons.close,
                  tooltip: l.sup_remove_line,
                  onPressed: _lines.length <= 1
                      ? null
                      : () => setState(() {
                            _lines.removeAt(i).qty.dispose();
                          }),
                ),
              ],
            ),
            SizedBox(height: t.spacing.md),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('sup-rec-add-line'),
              label: l.sup_add_item,
              icon: Icons.add,
              size: AppControlSize.sm,
              onPressed: () => setState(() => _lines.add(_RLine())),
            ),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(key: const ValueKey('sup-rec-note'), label: l.sup_note_optional, controller: _note),
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
