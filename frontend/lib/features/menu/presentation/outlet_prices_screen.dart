import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/outlet_prices_models.dart';
import '../data/outlet_prices_repository.dart';
import 'outlet_prices_adjust_dialog.dart';

const _nameWidth = 260.0;
const _cellWidth = 190.0;

/// Menu > Outlet prices (PLAN 2.7): products down, outlets across. A cell shows
/// the outlet's price or "Base ₹350", a strike-through when not listed and a
/// red dot when 86'd. Edits wait in a pending bar and go out in one save.
/// Needs `menu.edit`; without `menu.central` only the current outlet's column.
class OutletPricesScreen extends ConsumerStatefulWidget {
  const OutletPricesScreen({super.key});

  @override
  ConsumerState<OutletPricesScreen> createState() => _OutletPricesScreenState();
}

class _OutletPricesScreenState extends ConsumerState<OutletPricesScreen> {
  final Map<String, OpChange> _pending = {};
  final Set<String> _expanded = {};
  String _search = '';
  String _category = '';
  String? _phoneOutlet;
  bool _saving = false;
  String? _error;

  // --- pending edits ----------------------------------------------------------

  static bool _samePrice(String? a, String? b) {
    if (a == null || b == null) return a == b;
    final x = double.tryParse(a);
    final y = double.tryParse(b);
    return x != null && y != null && x == y;
  }

  void _edit(
    String key,
    OpChange template,
    OpCell? orig, {
    bool priceChanged = false,
    String? price,
    bool? listed,
  }) {
    var c = _pending[key] ?? template;
    if (priceChanged) c = c.copyWith(priceSet: true, price: price, clearPrice: price == null);
    if (listed != null) c = c.copyWith(listed: listed);
    final samePrice = !c.priceSet || _samePrice(c.price, orig?.price);
    final sameListed = c.listed == null || c.listed == (orig?.listed ?? true);
    setState(() {
      _error = null;
      if (samePrice && sameListed) {
        _pending.remove(key);
      } else {
        _pending[key] = OpChange(
          outletId: c.outletId,
          productId: c.productId,
          variantId: c.variantId,
          comboId: c.comboId,
          priceSet: c.priceSet && !samePrice,
          price: samePrice ? null : c.price,
          listed: sameListed ? null : c.listed,
        );
      }
    });
  }

  Future<void> _save(String idsKey) async {
    final l = context.moL10n;
    final count = _pending.length;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(outletPricesRepositoryProvider).save(_pending.values.toList());
      _pending.clear();
      ref.invalidate(outletPricesProvider);
      if (mounted) {
        setState(() => _saving = false);
        showAppToast(context, l.mo_op_saved(count));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = moErrorMessage(l, e);
        });
      }
    }
  }

  Future<void> _adjust(OpMatrix m) async {
    final l = context.moL10n;
    final applied = await showDialog<int>(
      context: context,
      builder: (_) => OutletPricesAdjustDialog(
        outlets: m.outlets,
        categories: m.categories,
        initialOutletId: _phoneOutlet,
      ),
    );
    if (applied == null) return;
    ref.invalidate(outletPricesProvider);
    if (mounted) showAppToast(context, l.mo_op_adjusted(applied));
  }

  // --- build ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final session = ref.watch(sessionProvider).session;
    final canCentral = can(ref, Perm.menuCentral, AccessLevel.edit);
    final canEdit = canCentral || can(ref, Perm.menuEdit, AccessLevel.edit);
    final currentId = session?.outlet.id ?? '';
    // Without menu.central only the current outlet's column is loaded.
    final ids = <String>{
      if (canCentral) for (final o in session?.outlets ?? const <OutletAccess>[]) o.id,
      if (currentId.isNotEmpty) currentId,
    }.toList()
      ..sort();
    final idsKey = ids.join(',');
    final matrix = ref.watch(outletPricesProvider(idsKey));

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= moTableMinWidth;
          return Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: l.mo_op_title,
                  breadcrumb: l.mo_op_breadcrumb,
                  actions: [
                    if (canEdit && matrix.hasValue)
                      AppButton(
                        key: const ValueKey('mo-op-adjust'),
                        label: l.mo_op_adjust,
                        icon: Icons.percent,
                        onPressed: () => _adjust(matrix.requireValue),
                      ),
                  ],
                ),
                Expanded(
                  child: matrix.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => ErrorState(
                      message: moErrorMessage(l, e),
                      onRetry: () => ref.invalidate(outletPricesProvider),
                    ),
                    data: (m) => _body(context, m, wide, canEdit),
                  ),
                ),
                if (_pending.isNotEmpty) _pendingBar(context, idsKey),
              ],
            ),
          );
        }),
      ),
    );
  }

  List<OpProductRow> _filtered(OpMatrix m) {
    final q = _search.trim().toLowerCase();
    return [
      for (final r in m.rows)
        if ((q.isEmpty || r.name.toLowerCase().contains(q)) && (_category.isEmpty || r.categoryId == _category)) r,
    ];
  }

  Widget _toolbar(BuildContext context, OpMatrix m) {
    final t = context.tokens;
    final l = context.moL10n;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.sm),
      child: Wrap(
        spacing: t.spacing.md,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [
          SizedBox(
            width: 260,
            child: AppTextField(
              key: const ValueKey('mo-op-search'),
              label: l.mo_op_search,
              hint: l.mo_op_search_hint,
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          SizedBox(
            width: 220,
            child: AppSelect<String>(
              key: const ValueKey('mo-op-category'),
              label: l.mo_op_category,
              value: _category,
              items: [
                AppSelectItem<String>('', l.mo_op_category_all),
                for (final c in m.categories) AppSelectItem<String>(c.$1, c.$2),
              ],
              onChanged: (v) => setState(() => _category = v ?? ''),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, OpMatrix m, bool wide, bool canEdit) {
    final l = context.moL10n;
    if (m.outlets.isEmpty || (m.rows.isEmpty && m.combos.isEmpty)) {
      return EmptyState(title: l.mo_op_empty_title, message: l.mo_op_empty_message);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(context, m),
        Expanded(child: wide ? _matrix(context, m, canEdit) : _phoneList(context, m, canEdit)),
      ],
    );
  }

  // --- wide matrix --------------------------------------------------------------

  Widget _matrix(BuildContext context, OpMatrix m, bool canEdit) {
    final t = context.tokens;
    final l = context.moL10n;
    final rows = _filtered(m);
    final combos = _category.isEmpty && _search.trim().isEmpty ? m.combos : const <OpComboRow>[];
    final items = <Widget>[];
    for (final r in rows) {
      items.add(_productRow(context, m, r, canEdit));
      if (_expanded.contains(r.productId)) {
        for (final v in r.variants) {
          items.add(_variantRow(context, m, r, v, canEdit));
        }
      }
    }
    if (combos.isNotEmpty) {
      items.add(Padding(
        padding: EdgeInsets.only(top: t.spacing.md, bottom: t.spacing.xs),
        child: Text(l.mo_op_combos, style: Theme.of(context).textTheme.titleSmall),
      ));
      for (final c in combos) {
        items.add(_comboRow(context, m, c, canEdit));
      }
    }
    if (rows.isEmpty && combos.isEmpty) {
      return EmptyState(title: l.mo_op_no_match);
    }
    return LayoutBuilder(builder: (context, c) {
      final width = math.max(c.maxWidth, _nameWidth + _cellWidth * m.outlets.length);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _headerRow(context, m),
              Expanded(child: ListView(children: items)),
            ],
          ),
        ),
      );
    });
  }

  Widget _headerRow(BuildContext context, OpMatrix m) {
    final t = context.tokens;
    final l = context.moL10n;
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(color: t.color.content.secondary);
    return Container(
      key: const ValueKey('mo-op-header'),
      color: context.ext.subtleFill,
      padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
      child: Row(
        children: [
          SizedBox(width: _nameWidth, child: Padding(padding: EdgeInsets.only(left: t.spacing.sm), child: Text(l.mo_op_col_product, style: style))),
          for (final o in m.outlets)
            SizedBox(
              width: _cellWidth,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
                child: Text(o.name, key: ValueKey('mo-op-head-${o.id}'), style: style, overflow: TextOverflow.ellipsis),
              ),
            ),
        ],
      ),
    );
  }

  BoxDecoration _rowDecoration(BuildContext context) => BoxDecoration(
        border: Border(bottom: BorderSide(color: context.tokens.color.border.subtle)),
      );

  Widget _productRow(BuildContext context, OpMatrix m, OpProductRow r, bool canEdit) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    final hasVariants = r.variants.isNotEmpty;
    return Container(
      key: ValueKey('mo-op-row-${r.productId}'),
      decoration: _rowDecoration(context),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: _nameWidth,
            child: Row(
              children: [
                if (hasVariants)
                  IconButton(
                    key: ValueKey('mo-op-expand-${r.productId}'),
                    tooltip: l.mo_op_variants,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(_expanded.contains(r.productId) ? Icons.expand_less : Icons.expand_more),
                    onPressed: () => setState(() {
                      if (!_expanded.remove(r.productId)) _expanded.add(r.productId);
                    }),
                  )
                else
                  SizedBox(width: t.spacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.name, style: text.titleSmall),
                      Text(
                        '${r.categoryName ?? ''} · ${l.mo_op_base(formatWire(r.basePrice))}',
                        style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          for (final o in m.outlets) SizedBox(width: _cellWidth, child: _cellFor(context, o.id, r, canEdit)),
        ],
      ),
    );
  }

  Widget _variantRow(BuildContext context, OpMatrix m, OpProductRow r, OpVariantRow v, bool canEdit) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Container(
      key: ValueKey('mo-op-vrow-${v.variantId}'),
      decoration: _rowDecoration(context),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        children: [
          SizedBox(
            width: _nameWidth,
            child: Padding(
              padding: EdgeInsets.only(left: t.spacing.xl),
              child: Text('${r.name} · ${v.name}', style: text.bodyMedium, overflow: TextOverflow.ellipsis),
            ),
          ),
          for (final o in m.outlets) SizedBox(width: _cellWidth, child: _variantCell(context, o.id, v, canEdit)),
        ],
      ),
    );
  }

  Widget _comboRow(BuildContext context, OpMatrix m, OpComboRow c, bool canEdit) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    return Container(
      key: ValueKey('mo-op-crow-${c.comboId}'),
      decoration: _rowDecoration(context),
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        children: [
          SizedBox(
            width: _nameWidth,
            child: Padding(
              padding: EdgeInsets.only(left: t.spacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, style: text.titleSmall),
                  Text(
                    l.mo_op_base(formatWire(c.basePrice)),
                    style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                  ),
                ],
              ),
            ),
          ),
          for (final o in m.outlets) SizedBox(width: _cellWidth, child: _comboCell(context, o.id, c, canEdit)),
        ],
      ),
    );
  }

  // --- cells ----------------------------------------------------------------------

  Widget _cellFor(BuildContext context, String outletId, OpProductRow r, bool canEdit) {
    final orig = r.cell(outletId);
    final k = '$outletId|p:${r.productId}';
    final pending = _pending[k];
    final template = OpChange(outletId: outletId, productId: r.productId);
    return _PriceCell(
      idKey: '${r.productId}-$outletId',
      base: r.basePrice,
      price: pending != null && pending.priceSet ? pending.price : orig?.price,
      listed: pending?.listed ?? orig?.listed ?? true,
      is86: orig?.is86 ?? false,
      dirty: pending != null,
      editable: canEdit,
      showListed: true,
      onPrice: (p) => _edit(k, template, orig, priceChanged: true, price: p),
      onListed: (v) => _edit(k, template, orig, listed: v),
    );
  }

  Widget _variantCell(BuildContext context, String outletId, OpVariantRow v, bool canEdit) {
    final orig = v.cell(outletId);
    final k = '$outletId|v:${v.variantId}';
    final pending = _pending[k];
    final template = OpChange(outletId: outletId, variantId: v.variantId);
    return _PriceCell(
      idKey: 'v-${v.variantId}-$outletId',
      base: v.basePrice,
      price: pending != null && pending.priceSet ? pending.price : orig?.price,
      listed: true,
      is86: false,
      dirty: pending != null,
      editable: canEdit,
      showListed: false,
      onPrice: (p) => _edit(k, template, orig, priceChanged: true, price: p),
      onListed: (_) {},
    );
  }

  Widget _comboCell(BuildContext context, String outletId, OpComboRow c, bool canEdit) {
    final orig = c.cell(outletId);
    final k = '$outletId|c:${c.comboId}';
    final pending = _pending[k];
    final template = OpChange(outletId: outletId, comboId: c.comboId);
    return _PriceCell(
      idKey: 'c-${c.comboId}-$outletId',
      base: c.basePrice,
      price: pending != null && pending.priceSet ? pending.price : orig?.price,
      listed: pending?.listed ?? orig?.listed ?? true,
      is86: false,
      dirty: pending != null,
      editable: canEdit,
      showListed: true,
      onPrice: (p) => _edit(k, template, orig, priceChanged: true, price: p),
      onListed: (v) => _edit(k, template, orig, listed: v),
    );
  }

  // --- phone: pick an outlet, then a list ---------------------------------------------

  Widget _phoneList(BuildContext context, OpMatrix m, bool canEdit) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    final outletId = m.outlets.any((o) => o.id == _phoneOutlet) ? _phoneOutlet! : m.outlets.first.id;
    final rows = _filtered(m);
    return ListView(
      children: [
        AppSelect<String>(
          key: const ValueKey('mo-op-outlet-pick'),
          label: l.mo_op_pick_outlet,
          value: outletId,
          items: [for (final o in m.outlets) AppSelectItem<String>(o.id, o.name)],
          onChanged: (v) => setState(() => _phoneOutlet = v),
        ),
        SizedBox(height: t.spacing.md),
        for (final r in rows)
          Container(
            key: ValueKey('mo-op-card-${r.productId}'),
            margin: EdgeInsets.only(bottom: t.spacing.sm),
            padding: EdgeInsets.all(t.spacing.sm),
            decoration: BoxDecoration(
              border: Border.all(color: t.color.border.subtle),
              borderRadius: BorderRadius.circular(t.radius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(r.name, style: text.titleSmall),
                Text(
                  '${r.categoryName ?? ''} · ${l.mo_op_base(formatWire(r.basePrice))}',
                  style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                ),
                SizedBox(height: t.spacing.xs),
                _cellFor(context, outletId, r, canEdit),
                for (final v in r.variants) ...[
                  SizedBox(height: t.spacing.xs),
                  Text(v.name, style: text.bodySmall),
                  _variantCell(context, outletId, v, canEdit),
                ],
              ],
            ),
          ),
        if (_category.isEmpty && _search.trim().isEmpty)
          for (final c in m.combos)
            Container(
              key: ValueKey('mo-op-ccard-${c.comboId}'),
              margin: EdgeInsets.only(bottom: t.spacing.sm),
              padding: EdgeInsets.all(t.spacing.sm),
              decoration: BoxDecoration(
                border: Border.all(color: t.color.border.subtle),
                borderRadius: BorderRadius.circular(t.radius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(c.name, style: text.titleSmall),
                  _comboCell(context, outletId, c, canEdit),
                ],
              ),
            ),
      ],
    );
  }

  // --- pending bar --------------------------------------------------------------------

  Widget _pendingBar(BuildContext context, String idsKey) {
    final t = context.tokens;
    final l = context.moL10n;
    return Container(
      key: const ValueKey('mo-op-pending-bar'),
      margin: EdgeInsets.only(top: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('mo-op-error'), message: _error!),
            SizedBox(height: t.spacing.sm),
          ],
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.mo_op_pending(_pending.length), key: const ValueKey('mo-op-pending-count')),
              AppButton(
                key: const ValueKey('mo-op-discard'),
                label: l.mo_op_discard,
                variant: AppButtonVariant.ghost,
                onPressed: _saving ? null : () => setState(_pending.clear),
              ),
              AppButton(
                key: const ValueKey('mo-op-save'),
                label: l.mo_save,
                variant: AppButtonVariant.primary,
                loading: _saving,
                onPressed: _saving ? null : () => _save(idsKey),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One price cell: the price (or "Base ₹350"), a listed toggle and an 86 dot.
/// Tapping the price edits it in place; an empty price goes back to base.
class _PriceCell extends StatefulWidget {
  const _PriceCell({
    required this.idKey,
    required this.base,
    required this.price,
    required this.listed,
    required this.is86,
    required this.dirty,
    required this.editable,
    required this.showListed,
    required this.onPrice,
    required this.onListed,
  });

  final String idKey;
  final String base;
  final String? price;
  final bool listed;
  final bool is86;
  final bool dirty;
  final bool editable;
  final bool showListed;
  final ValueChanged<String?> onPrice;
  final ValueChanged<bool> onListed;

  @override
  State<_PriceCell> createState() => _PriceCellState();
}

class _PriceCellState extends State<_PriceCell> {
  bool _editing = false;
  bool _invalid = false;
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _start() {
    _controller.text = widget.price == null ? '' : (double.tryParse(widget.price!)?.toStringAsFixed(2) ?? widget.price!);
    setState(() {
      _editing = true;
      _invalid = false;
    });
  }

  void _commit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _editing = false);
      widget.onPrice(null);
      return;
    }
    final v = double.tryParse(text);
    if (v == null || v < 0) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _editing = false);
    widget.onPrice(v.toStringAsFixed(2));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final id = widget.idKey;
    final muted = t.color.content.secondary;
    const compact = BoxConstraints.tightFor(width: 32, height: 32);

    Widget content;
    if (_editing) {
      content = Row(
        children: [
          Expanded(
            child: TextField(
              key: ValueKey('mo-op-input-$id'),
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onSubmitted: (_) => _commit(),
              decoration: InputDecoration(
                isDense: true,
                prefixText: '₹',
                errorText: _invalid ? l.mo_op_invalid_price : null,
                errorStyle: const TextStyle(fontSize: 10),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('mo-op-ok-$id'),
            tooltip: l.mo_op_apply_edit,
            iconSize: 18,
            padding: EdgeInsets.zero,
            constraints: compact,
            icon: const Icon(Icons.check),
            onPressed: _commit,
          ),
          IconButton(
            key: ValueKey('mo-op-cancel-$id'),
            tooltip: l.mo_cancel,
            iconSize: 18,
            padding: EdgeInsets.zero,
            constraints: compact,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _editing = false),
          ),
        ],
      );
    } else {
      final label = widget.price != null ? formatWire(widget.price!) : l.mo_op_base(formatWire(widget.base));
      content = Row(
        children: [
          if (widget.is86)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Tooltip(
                message: l.mo_op_is86,
                child: Container(
                  key: ValueKey('mo-op-86-$id'),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: context.ext.statusRed, shape: BoxShape.circle),
                ),
              ),
            ),
          Expanded(
            child: InkWell(
              key: ValueKey('mo-op-cell-$id'),
              onTap: widget.editable ? _start : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  label,
                  key: ValueKey('mo-op-price-$id'),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    decoration: widget.listed ? null : TextDecoration.lineThrough,
                    color: widget.listed
                        ? (widget.price != null ? t.color.content.primary : muted)
                        : t.color.content.muted,
                    fontWeight: widget.price != null ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
          if (widget.showListed)
            IconButton(
              key: ValueKey('mo-op-listed-$id'),
              tooltip: widget.listed ? l.mo_op_listed : l.mo_op_not_listed,
              iconSize: 18,
              padding: EdgeInsets.zero,
              constraints: compact,
              icon: Icon(widget.listed ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: widget.editable ? () => widget.onListed(!widget.listed) : null,
            ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: widget.dirty ? context.ext.accentSubtle : null,
        borderRadius: BorderRadius.circular(t.radius.sm),
      ),
      child: content,
    );
  }
}
