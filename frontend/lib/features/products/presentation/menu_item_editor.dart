import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../menu/data/menu_repository.dart';
import '../../online_order/data/online_order_models.dart';
import '../../online_order/presentation/online_order_widgets.dart';
import '../../pos/presentation/pos_format.dart';
import '../../tax/data/tax_repository.dart';
import '../data/products_repository.dart';

/// One size row while editing. Controllers are owned by the editor state.
class _SizeRow {
  _SizeRow({this.id, String name = '', String price = '', this.isDefault = false})
      : name = TextEditingController(text: name),
        price = TextEditingController(text: price);

  final String? id;
  final TextEditingController name;
  final TextEditingController price;
  bool isDefault;

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

String _priceText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// Quick editor for one menu item: name, category, food type, sizes and
/// prices, tax and a till preview. Opens beside the list on wide screens and
/// as a sheet on phones. [product] null means a new item.
class MenuItemEditor extends ConsumerStatefulWidget {
  const MenuItemEditor({
    super.key,
    required this.product,
    required this.categories,
    required this.taxClasses,
    required this.onClose,
    required this.onSaved,
    this.onOpenFull,
  });

  final MenuProduct? product;
  final List<MenuCategory> categories;
  final List<TaxClass> taxClasses;
  final VoidCallback onClose;
  final VoidCallback onSaved;

  /// Opens the full editor (modifiers, channels, recipe, images).
  final VoidCallback? onOpenFull;

  @override
  ConsumerState<MenuItemEditor> createState() => _MenuItemEditorState();
}

class _MenuItemEditorState extends ConsumerState<MenuItemEditor> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  String? _categoryId;
  String? _taxClassId;
  String? _foodType;
  final List<_SizeRow> _sizes = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(text: p == null ? '' : _priceText(p.price));
    _categoryId = p?.categoryId;
    _taxClassId = p?.taxClassId;
    _foodType = p?.foodType;
    for (final v in p?.variants ?? const <MenuVariant>[]) {
      _sizes.add(_SizeRow(id: v.id, name: v.name, price: _priceText(v.price), isDefault: v.isDefault));
    }
    _name.addListener(_refresh);
    _price.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    for (final s in _sizes) {
      s.dispose();
    }
    super.dispose();
  }

  void _addSize() {
    setState(() {
      if (_sizes.isEmpty) {
        // The single price becomes the first (default) size.
        _sizes.add(_SizeRow(name: 'Regular', price: _price.text, isDefault: true));
      }
      _sizes.add(_SizeRow());
    });
  }

  void _removeSize(int i) {
    setState(() {
      final wasDefault = _sizes[i].isDefault;
      _sizes.removeAt(i).dispose();
      if (_sizes.length == 1) {
        _price.text = _sizes.single.price.text;
        _sizes.removeAt(0).dispose();
      } else if (wasDefault && _sizes.isNotEmpty) {
        _sizes.first.isDefault = true;
      }
    });
  }

  List<double> get _prices => _sizes.isEmpty
      ? [double.tryParse(_price.text.trim()) ?? 0]
      : [for (final s in _sizes) double.tryParse(s.price.text.trim()) ?? 0];

  String? _validate() {
    if (_name.text.trim().isEmpty) return 'Give the item a name.';
    if (_sizes.isEmpty) {
      if (double.tryParse(_price.text.trim()) == null) return 'Enter a price.';
    } else {
      for (final s in _sizes) {
        if (s.name.text.trim().isEmpty) return 'Every size needs a name.';
        if (double.tryParse(s.price.text.trim()) == null) return 'Every size needs a price.';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final variants = [
      for (final s in _sizes)
        MenuVariant(
          id: s.id,
          name: s.name.text.trim(),
          price: double.parse(s.price.text.trim()),
          isDefault: s.isDefault,
        ),
    ];
    final basePrice = variants.isEmpty
        ? double.parse(_price.text.trim())
        : variants.firstWhere((v) => v.isDefault, orElse: () => variants.first).price;
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'price': basePrice.toStringAsFixed(2),
      'categoryId': _categoryId,
      'taxClassId': _taxClassId,
      'foodType': _foodType,
    };
    try {
      final menu = ref.read(menuRepositoryProvider);
      var id = widget.product?.id;
      if (id == null) {
        id = (await ref.read(productsRepositoryProvider).create(body)).id;
      } else {
        await menu.updateProduct(id, body);
      }
      final hadSizes = widget.product?.variants.isNotEmpty ?? false;
      if (variants.isNotEmpty || hadSizes) await menu.setVariants(id, variants);
      if (!mounted) return;
      widget.onSaved();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiError.from(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final isNew = widget.product == null;
    final gap = SizedBox(height: t.spacing.md);
    return Material(
      color: context.pos.card,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.xs, t.spacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isNew ? 'New item' : 'Edit item',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (widget.onOpenFull != null)
                  TextButton.icon(
                    key: const ValueKey('menu-editor-full'),
                    onPressed: widget.onOpenFull,
                    icon: const Icon(Icons.tune),
                    label: const Text('More options'),
                  ),
                AppIconButton(
                  key: const ValueKey('menu-editor-close'),
                  icon: Icons.close,
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          Divider(height: 1, color: context.pos.cardBorder),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(t.spacing.md),
              children: [
                AppTextField(
                  key: const ValueKey('menu-editor-name'),
                  label: 'Name',
                  controller: _name,
                  autofocus: isNew,
                ),
                gap,
                AppSelect<String?>(
                  label: 'Category',
                  value: _categoryId,
                  items: [
                    const AppSelectItem(null, 'No category'),
                    for (final c in widget.categories) AppSelectItem(c.id, c.name),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                gap,
                _Label('Food type'),
                AppSegmentedBar(
                  segments: [
                    // Tapping the chosen type again clears it.
                    for (final (wire, label) in const [('VEG', 'Veg'), ('NON_VEG', 'Non-veg'), ('EGG', 'Egg')])
                      AppSegment(
                        key: ValueKey('menu-editor-food-$wire'),
                        label: label,
                        selected: _foodType == wire,
                        onTap: () => setState(() => _foodType = _foodType == wire ? null : wire),
                      ),
                  ],
                ),
                gap,
                _Label('Sizes and prices'),
                if (_sizes.isEmpty)
                  AppTextField(
                    key: const ValueKey('menu-editor-price'),
                    label: 'Price (₹)',
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  )
                else
                  for (var i = 0; i < _sizes.length; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: t.spacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            flex: 3,
                            child: AppTextField(
                              key: ValueKey('menu-editor-size-name-$i'),
                              label: i == 0 ? 'Size' : '',
                              controller: _sizes[i].name,
                              onChanged: (_) => _refresh(),
                            ),
                          ),
                          SizedBox(width: t.spacing.sm),
                          Expanded(
                            flex: 2,
                            child: AppTextField(
                              key: ValueKey('menu-editor-size-price-$i'),
                              label: i == 0 ? 'Price (₹)' : '',
                              controller: _sizes[i].price,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              onChanged: (_) => _refresh(),
                            ),
                          ),
                          AppIconButton(
                            key: ValueKey('menu-editor-size-remove-$i'),
                            icon: Icons.delete_outline,
                            tooltip: 'Remove size',
                            onPressed: () => _removeSize(i),
                          ),
                        ],
                      ),
                    ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('menu-editor-add-size'),
                    onPressed: _addSize,
                    icon: const Icon(Icons.add),
                    label: Text(_sizes.isEmpty ? 'Add sizes (small, large…)' : 'Add size'),
                  ),
                ),
                gap,
                _Label('Tax'),
                _TaxPicker(
                  classes: widget.taxClasses,
                  value: _taxClassId,
                  onChanged: (v) => setState(() => _taxClassId = v),
                ),
                SizedBox(height: t.spacing.lg),
                _Label('Looks like this on the till'),
                Center(
                  child: TillTilePreview(
                    name: _name.text.trim().isEmpty ? 'Item name' : _name.text.trim(),
                    prices: _prices,
                    foodType: parseFoodType(_foodType),
                    sizes: _sizes.length,
                  ),
                ),
                if (_error != null) ...[
                  gap,
                  InlineAlert(tone: StatusTone.danger, message: _error!),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: context.pos.cardBorder),
          Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Row(
              children: [
                Expanded(
                  child: AppButton(
                    key: const ValueKey('menu-editor-discard'),
                    label: 'Discard',
                    onPressed: _saving ? null : widget.onClose,
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: AppButton(
                    key: const ValueKey('menu-editor-save'),
                    label: isNew ? 'Add item' : 'Save',
                    variant: AppButtonVariant.primary,
                    loading: _saving,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: t.spacing.xs),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: t.color.content.secondary),
      ),
    );
  }
}

/// Tax choice: a segmented bar for up to two classes, a dropdown otherwise.
class _TaxPicker extends StatelessWidget {
  const _TaxPicker({required this.classes, required this.value, required this.onChanged});

  final List<TaxClass> classes;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    if (classes.length <= 2) {
      return AppSegmentedBar(
        segments: [
          AppSegment(
            key: const ValueKey('menu-editor-tax-category'),
            label: 'From category',
            selected: value == null,
            onTap: () => onChanged(null),
          ),
          for (final c in classes)
            AppSegment(
              key: ValueKey('menu-editor-tax-${c.id}'),
              label: c.name,
              selected: value == c.id,
              onTap: () => onChanged(c.id),
            ),
        ],
      );
    }
    return AppSelect<String?>(
      label: 'Tax',
      value: value,
      items: [
        const AppSelectItem(null, 'From category'),
        for (final c in classes) AppSelectItem(c.id, c.name),
      ],
      onChanged: onChanged,
    );
  }
}

/// "₹120" or "₹120 – ₹240" for a list of prices.
String priceRangeText(List<double> prices) {
  if (prices.isEmpty) return formatRupees(0);
  final lo = prices.reduce((a, b) => a < b ? a : b);
  final hi = prices.reduce((a, b) => a > b ? a : b);
  return lo == hi ? formatRupees(lo) : '${formatRupees(lo)} – ${formatRupees(hi)}';
}

/// A small copy of the POS item tile, so the owner sees the change before saving.
class TillTilePreview extends StatelessWidget {
  const TillTilePreview({
    super.key,
    required this.name,
    required this.prices,
    required this.foodType,
    required this.sizes,
  });

  final String name;
  final List<double> prices;
  final FoodType foodType;
  final int sizes;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final lo = prices.isEmpty ? 0.0 : prices.reduce((a, b) => a < b ? a : b);
    return Container(
      key: const ValueKey('menu-editor-preview'),
      width: MenuTokens.previewWidth,
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        color: context.pos.sunk,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: context.pos.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              FoodDot(type: foodType, size: 14),
              const Spacer(),
              if (sizes > 1)
                Text('$sizes sizes', style: text.labelSmall?.copyWith(color: t.color.content.secondary)),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          SizedBox(height: t.spacing.xs),
          Text(
            sizes > 1 ? 'from ${formatRupees(lo)}' : formatRupees(lo),
            style: text.bodyMedium?.copyWith(color: t.color.content.secondary, fontFeatures: kTabularFigures),
          ),
        ],
      ),
    );
  }
}
