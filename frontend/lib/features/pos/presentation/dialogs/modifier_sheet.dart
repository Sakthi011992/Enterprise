import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/pos_models.dart';
import '../modifier_rules.dart';
import '../pos_format.dart';
import '../pos_variant_sheet.dart';
import '../pos_widgets.dart';
import 'dialog_frame.dart';

/// What the sheet returns when staff add the product.
class ModifierSelection {
  const ModifierSelection({
    this.variantId,
    this.optionIds = const [],
    required this.seat,
    this.note,
    this.quantity = 1,
  });

  final String? variantId;
  final List<String> optionIds;
  final int seat;
  final String? note;
  final int quantity;
}

/// The item sheet every POS product opens: size, modifier groups (each group's
/// min and max enforced), seat, note and quantity. Resolves to null when
/// dismissed.
Future<ModifierSelection?> showModifierSheet(
  BuildContext context, {
  required PosProduct product,
  PosVariant? variant,
  required List<PosModifierGroup> groups,
  required int covers,
  int initialSeat = 1,
  int initialQuantity = 1,
}) {
  // Dec 2026 redesign: same presentation as the variant sheet (bottom sheet on a
  // phone, dialog on tablet/web, solid card colour).
  return showPosSheet<ModifierSelection>(
    context,
    builder: (_) => _ModifierSheet(
      product: product,
      variant: variant,
      groups: groups,
      covers: covers < 1 ? 1 : covers,
      initialSeat: initialSeat,
      initialQuantity: initialQuantity,
    ),
  );
}

class _ModifierSheet extends StatefulWidget {
  const _ModifierSheet({
    required this.product,
    this.variant,
    required this.groups,
    required this.covers,
    required this.initialSeat,
    this.initialQuantity = 1,
  });

  final PosProduct product;
  final PosVariant? variant;
  final List<PosModifierGroup> groups;
  final int covers;
  final int initialSeat;

  /// From the POS qty row (1, 2, 3, 5).
  final int initialQuantity;

  @override
  State<_ModifierSheet> createState() => _ModifierSheetState();
}

class _ModifierSheetState extends State<_ModifierSheet> {
  late String? _variantId = widget.variant?.id ?? widget.product.defaultVariant?.id;
  final Set<String> _selected = {};
  late int _seat = widget.initialSeat.clamp(1, widget.covers).toInt();
  late int _quantity = widget.initialQuantity < 1 ? 1 : widget.initialQuantity;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  PosVariant? get _variant {
    for (final v in widget.product.variants) {
      if (v.id == _variantId) return v;
    }
    return null;
  }

  num get _unitPrice {
    final base = _variant?.priceValue ?? widget.product.priceValue;
    return base + modifierDelta(widget.groups, _selected);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final errors = modifierErrors(widget.groups, _selected);
    final valid = errors.isEmpty;

    return Padding(
      padding: EdgeInsets.only(
        left: t.spacing.lg,
        right: t.spacing.lg,
        top: t.spacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + t.spacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.product.name, style: theme.textTheme.titleLarge),
            SizedBox(height: t.spacing.xs),
            Text(
              widget.groups.isEmpty ? 'Seat and notes' : 'Modifiers and notes',
              style: TextStyle(color: t.color.content.secondary),
            ),
            if (widget.product.variants.length > 1) ...[
              SizedBox(height: t.spacing.md),
              const _SectionLabel('Size'),
              PosSizeGrid(
                variants: widget.product.variants,
                selectedId: _variantId,
                onSelect: (v) => setState(() => _variantId = v.id),
              ),
            ],
            for (final group in widget.groups) ...[
              SizedBox(height: t.spacing.md),
              _SectionLabel(_groupHeading(group)),
              Wrap(
                spacing: t.spacing.sm,
                runSpacing: t.spacing.sm,
                children: [
                  for (final option in group.options)
                    PosChoiceChip(
                      label: option.priceDeltaValue == 0
                          ? option.name
                          : '${option.name} +${formatRupees(option.priceDeltaValue)}',
                      selected: _selected.contains(option.id),
                      onTap: () => setState(() {
                        final next = toggleModifierOption(group, _selected, option.id);
                        _selected
                          ..clear()
                          ..addAll(next);
                      }),
                    ),
                ],
              ),
              if (errors[group.id] != null) ...[
                SizedBox(height: t.spacing.xs),
                Text(
                  errors[group.id]!,
                  style: TextStyle(color: t.color.content.danger, fontWeight: FontWeight.w600),
                ),
              ],
            ],
            SizedBox(height: t.spacing.md),
            const _SectionLabel('Seat'),
            PosSeatBar(covers: widget.covers, seat: _seat, onSeat: (s) => setState(() => _seat = s)),
            SizedBox(height: t.spacing.md),
            AppTextField(label: 'Note for the kitchen or bar', controller: _note),
            SizedBox(height: t.spacing.md),
            Row(
              children: [
                PosStepper(value: _quantity, onChanged: (q) => setState(() => _quantity = q)),
                const Spacer(),
                Text(
                  formatRupees(_unitPrice * _quantity),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            Text(
              'The final price is confirmed on the order, after happy hour and area pricing.',
              style: TextStyle(color: t.color.content.muted, fontSize: 12),
            ),
            SizedBox(height: t.spacing.lg),
            AppButton(
              key: const ValueKey('pos-item-add'),
              label: valid ? 'Add to order' : 'Fix the options above',
              variant: AppButtonVariant.primary,
              onPressed: valid
                  ? () => Navigator.of(context).pop(
                        ModifierSelection(
                          variantId: _variantId,
                          optionIds: _selected.toList(),
                          seat: _seat,
                          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                          quantity: _quantity,
                        ),
                      )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  static String _groupHeading(PosModifierGroup g) {
    if (g.minSelect > 0) return '${g.name} (required)';
    return g.name;
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: t.color.content.secondary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
