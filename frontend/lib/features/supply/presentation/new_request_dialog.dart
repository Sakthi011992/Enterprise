import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/supply_models.dart';
import '../data/supply_providers.dart';
import '../data/supply_repository.dart';
import '../data/outlet_directory.dart';
import '../domain/supply_rules.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// Opens "New request" (or edits [existing], a draft with its lines). Resolves
/// to the saved or submitted indent, or null when closed.
Future<Indent?> showNewRequestDialog(BuildContext context, {Indent? existing}) =>
    showDialog<Indent>(context: context, builder: (_) => _NewRequestDialog(existing: existing));

class _Line {
  _Line({this.itemId, this.name = '', this.unit = 'PC', String qty = ''}) : qty = TextEditingController(text: qty);

  String? itemId;
  String name;
  String unit;
  final TextEditingController qty;

  void dispose() => qty.dispose();
}

class _NewRequestDialog extends ConsumerStatefulWidget {
  const _NewRequestDialog({this.existing});

  final Indent? existing;

  @override
  ConsumerState<_NewRequestDialog> createState() => _NewRequestDialogState();
}

class _NewRequestDialogState extends ConsumerState<_NewRequestDialog> {
  String? _supplierId;
  String? _locationId;
  late final TextEditingController _needed;
  final _note = TextEditingController();
  final _lines = <_Line>[];
  String? _error;
  bool _busy = false;
  bool _suggesting = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final now = ref.read(supplyClockProvider)();
    _needed = TextEditingController(
      text: ex?.neededBy ?? supDateWire(DateTime(now.year, now.month, now.day).add(const Duration(days: 1))),
    );
    if (ex != null) {
      _supplierId = ex.fromOutletId;
      _locationId = ex.toLocationId;
      _note.text = ex.note ?? '';
      for (final line in ex.lines) {
        _lines.add(_Line(
          itemId: line.stockItemId,
          name: line.name,
          unit: line.unit,
          qty: _plain(line.requestedNum),
        ));
      }
    }
    if (_lines.isEmpty) _lines.add(_Line());
  }

  @override
  void dispose() {
    _needed.dispose();
    _note.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  static String _plain(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  String? _effectiveSupplier(List<SupOutlet> suppliers) {
    if (_supplierId != null && suppliers.any((s) => s.id == _supplierId)) return _supplierId;
    return suppliers.isEmpty ? null : suppliers.first.id;
  }

  String? _effectiveLocation(List<SupLocation> locations) {
    if (_locationId != null && locations.any((s) => s.id == _locationId)) return _locationId;
    return locations.isEmpty ? null : locations.first.id;
  }

  Future<void> _suggest(String supplierId, String locationId) async {
    final l = context.supL10n;
    setState(() {
      _suggesting = true;
      _error = null;
    });
    try {
      final found = await ref
          .read(supplyRepositoryProvider)
          .suggest(toLocationId: locationId, fromOutletId: supplierId);
      if (!mounted) return;
      setState(() {
        for (final s in found) {
          final text = _plain(num.tryParse(s.qty) ?? 0);
          final existing = _lines.where((x) => x.itemId == s.stockItemId);
          if (existing.isNotEmpty) {
            existing.first.qty.text = text;
            continue;
          }
          // Reuse the blank starter line before adding more.
          final blank = _lines.where((x) => x.itemId == null && x.qty.text.trim().isEmpty);
          if (blank.isNotEmpty) {
            blank.first
              ..itemId = s.stockItemId
              ..name = s.name
              ..unit = s.unit
              ..qty.text = text;
          } else {
            _lines.add(_Line(itemId: s.stockItemId, name: s.name, unit: s.unit, qty: text));
          }
        }
      });
      if (found.isEmpty) showAppToast(context, l.sup_suggest_none);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  Future<void> _save({required bool submit, required String? supplierId, required String? locationId}) async {
    final l = context.supL10n;
    if (supplierId == null) {
      setState(() => _error = l.sup_err_pick_supplier);
      return;
    }
    if (locationId == null) {
      setState(() => _error = l.sup_err_pick_location);
      return;
    }
    if (supParseDate(_needed.text) == null) {
      setState(() => _error = l.sup_err_date);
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
      if (!seen.add(line.itemId!)) {
        setState(() => _error = l.sup_err_duplicate_item);
        return;
      }
      lines.add(IndentLineInput(stockItemId: line.itemId!, qty: qtyWire(q)));
    }
    if (lines.isEmpty) {
      setState(() => _error = l.sup_err_no_lines);
      return;
    }
    final input = IndentInput(
      fromOutletId: supplierId,
      toLocationId: locationId,
      neededBy: _needed.text.trim(),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      lines: lines,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(supplyRepositoryProvider);
    try {
      var saved = widget.existing == null
          ? await repo.createIndent(input)
          : await repo.updateIndent(widget.existing!.id, input);
      if (submit) saved = await repo.submit(saved.id);
      if (mounted) Navigator.of(context).pop(saved);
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
    final suppliers = ref.watch(supSuppliersProvider).valueOrNull ?? const <SupOutlet>[];
    final locations = ref.watch(supLocationsProvider).valueOrNull ?? const <SupLocation>[];
    final supplierId = _effectiveSupplier(suppliers);
    final locationId = _effectiveLocation(locations);
    final items = locationId == null
        ? const <SupStockItem>[]
        : ref.watch(supStockItemsProvider(locationId)).valueOrNull ?? const <SupStockItem>[];

    // The picker holds the location's items plus any already on a line.
    final options = <String, ({String name, String unit})>{
      for (final s in items) if (!s.isLiquor) s.id: (name: s.name, unit: s.unit),
      for (final line in _lines)
        if (line.itemId != null) line.itemId!: (name: line.name, unit: line.unit),
    };

    return PosDialogFrame(
      width: 640,
      title: widget.existing == null ? l.sup_new_title : l.sup_edit_title,
      actions: [
        AppButton(
          key: const ValueKey('sup-new-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('sup-new-save'),
          label: l.sup_save_draft,
          onPressed: _busy ? null : () => _save(submit: false, supplierId: supplierId, locationId: locationId),
        ),
        AppButton(
          key: const ValueKey('sup-new-submit'),
          label: l.sup_submit,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : () => _save(submit: true, supplierId: supplierId, locationId: locationId),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('sup-new-supplier'),
            label: l.sup_supplier,
            value: supplierId,
            items: [for (final s in suppliers) AppSelectItem(s.id, s.name)],
            onChanged: (v) => setState(() => _supplierId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('sup-new-location'),
            label: l.sup_receiving_location,
            value: locationId,
            items: [for (final s in locations) AppSelectItem(s.id, s.name)],
            onChanged: (v) => setState(() => _locationId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('sup-new-needed'),
            label: l.sup_needed_by,
            controller: _needed,
            hint: l.sup_date_hint,
          ),
          SizedBox(height: t.spacing.md),
          Row(
            children: [
              Expanded(child: Text(l.sup_lines, style: Theme.of(context).textTheme.titleSmall)),
              AppButton(
                key: const ValueKey('sup-new-suggest'),
                label: l.sup_suggest_par,
                icon: Icons.auto_fix_high_outlined,
                size: AppControlSize.sm,
                loading: _suggesting,
                onPressed: supplierId == null || locationId == null || _suggesting
                    ? null
                    : () => _suggest(supplierId, locationId),
              ),
            ],
          ),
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
                        key: ValueKey('sup-new-line-item-$i'),
                        label: l.sup_item_n(i + 1),
                        value: _lines[i].itemId,
                        items: [for (final e in options.entries) AppSelectItem(e.key, e.value.name)],
                        onChanged: (v) => setState(() {
                          final line = _lines[i];
                          line.itemId = v;
                          if (v != null) {
                            line.name = options[v]?.name ?? '';
                            line.unit = options[v]?.unit ?? 'PC';
                          }
                        }),
                      ),
                      SizedBox(height: t.spacing.xs),
                      AppTextField(
                        key: ValueKey('sup-new-line-qty-$i'),
                        label: l.sup_qty_label(supUnitLabel(_lines[i].unit)),
                        controller: _lines[i].qty,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        helperText: _helper(_lines[i]),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
                AppIconButton(
                  key: ValueKey('sup-new-line-remove-$i'),
                  icon: Icons.close,
                  tooltip: l.sup_remove_line,
                  onPressed: _lines.length <= 1
                      ? null
                      : () => setState(() {
                            _lines.removeAt(i).dispose();
                          }),
                ),
              ],
            ),
            SizedBox(height: t.spacing.md),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('sup-new-add-line'),
              label: l.sup_add_item,
              icon: Icons.add,
              size: AppControlSize.sm,
              onPressed: () => setState(() => _lines.add(_Line())),
            ),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(key: const ValueKey('sup-new-note'), label: l.sup_note_optional, controller: _note),
          SupErrorLine(_error),
        ],
      ),
    );
  }

  String? _helper(_Line line) {
    final q = parseQty(line.qty.text);
    if (q == null || q <= 0 || line.itemId == null) return null;
    return supQty(q, line.unit);
  }
}
