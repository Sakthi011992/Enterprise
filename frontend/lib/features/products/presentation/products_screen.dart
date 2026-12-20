import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../../menu/data/menu_repository.dart';
import '../../online_order/data/online_order_models.dart';
import '../../online_order/presentation/online_order_widgets.dart';
import '../../tax/data/tax_repository.dart';
import 'menu_item_editor.dart';
import 'product_images_dialog.dart';

enum _MenuFilter { all, onSale, off, out86 }

/// Menu list: a clean table with filters, a floating bulk bar for selected
/// rows and a quick editor beside the list (a sheet on phones).
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});
  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();
  _MenuFilter _filter = _MenuFilter.all;
  String? _categoryId;
  final Set<String> _selected = {};

  /// Product open in the side editor; '' means a new item, null means closed.
  String? _editingId;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _wide(BuildContext context) => MediaQuery.sizeOf(context).width >= MenuTokens.sideEditorBreakpoint;

  void _reload() => ref.invalidate(menuProductsProvider);

  List<MenuProduct> _visible(List<MenuProduct> all) {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final p in all)
        if ((q.isEmpty || p.name.toLowerCase().contains(q)) &&
            (_categoryId == null || p.categoryId == _categoryId) &&
            switch (_filter) {
              _MenuFilter.all => true,
              _MenuFilter.onSale => p.isActive && !p.is86,
              _MenuFilter.off => !p.isActive,
              _MenuFilter.out86 => p.is86,
            })
          p,
    ];
  }

  Future<void> _openEditor(MenuProduct? product, List<MenuCategory> categories, List<TaxClass> taxes) async {
    if (_wide(context)) {
      setState(() => _editingId = product?.id ?? '');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pos.card,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: 0.94,
        child: MenuItemEditor(
          product: product,
          categories: categories,
          taxClasses: taxes,
          onClose: () => Navigator.pop(sheet),
          onSaved: () {
            Navigator.pop(sheet);
            _reload();
            showAppToast(context, product == null ? 'Item added' : 'Saved');
          },
          onOpenFull: product == null
              ? null
              : () {
                  Navigator.pop(sheet);
                  context.go('/menu/products/${product.id}');
                },
        ),
      ),
    );
  }

  /// Runs [action] on every selected product, then reloads and reports.
  Future<void> _bulk(String done, Future<void> Function(MenuProduct p) action, List<MenuProduct> all) async {
    final targets = [for (final p in all) if (_selected.contains(p.id)) p];
    if (targets.isEmpty) return;
    setState(() => _busy = true);
    var failed = 0;
    String? lastError;
    for (final p in targets) {
      try {
        await action(p);
      } catch (e) {
        failed++;
        lastError = ApiError.from(e).message;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (failed == 0) _selected.clear();
    });
    _reload();
    showAppToast(
      context,
      failed == 0 ? '$done ${targets.length} items' : '$failed of ${targets.length} failed: $lastError',
    );
  }

  Future<void> _bulkPrice(List<MenuProduct> all) async {
    final change = await showDialog<_PriceChange>(context: context, builder: (_) => const _PriceDialog());
    if (change == null) return;
    final menu = ref.read(menuRepositoryProvider);
    double apply(double v) => change.percent
        ? ((v * (100 + change.value) / 100) * 100).roundToDouble() / 100
        : change.value;
    await _bulk('Updated prices of', (p) async {
      if (p.variants.isEmpty) {
        await menu.updateProduct(p.id, {'price': apply(p.price).toStringAsFixed(2)});
      } else {
        final sized = [
          for (final v in p.variants)
            MenuVariant(id: v.id, name: v.name, price: apply(v.price), isDefault: v.isDefault, sortOrder: v.sortOrder),
        ];
        await menu.setVariants(p.id, sized);
        final def = sized.firstWhere((v) => v.isDefault, orElse: () => sized.first);
        await menu.updateProduct(p.id, {'price': def.price.toStringAsFixed(2)});
      }
    }, all);
  }

  Future<void> _bulkPick({
    required String title,
    required List<(String?, String)> options,
    required String field,
    required String done,
    required List<MenuProduct> all,
  }) async {
    final picked = await showModalBottomSheet<(String?,)>(
      context: context,
      backgroundColor: context.pos.card,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(title, style: Theme.of(sheet).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
            for (final (id, label) in options)
              ListTile(
                key: ValueKey('menu-bulk-option-${id ?? 'none'}'),
                title: Text(label),
                onTap: () => Navigator.pop(sheet, (id,)),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final menu = ref.read(menuRepositoryProvider);
    await _bulk(done, (p) => menu.updateProduct(p.id, {field: picked.$1}), all);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final products = ref.watch(menuProductsProvider);
    final categories = ref.watch(menuCategoriesProvider).valueOrNull ?? const <MenuCategory>[];
    final taxes = ref.watch(taxClassesProvider).valueOrNull ?? const <TaxClass>[];
    final wide = _wide(context);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final multiOutlet = (ref.watch(sessionProvider).session?.outlets.length ?? 0) > 1;

    final links = <(String, String, Key?)>[
      ('Categories', '/menu/categories', null),
      ('Modifiers', '/menu/modifiers', null),
      ('Combos', '/menu/combos', null),
      ('Happy hours', '/menu/happy-hours', null),
      if (multiOutlet) (context.moL10n.mo_op_tab, '/menu/outlet-prices', const ValueKey('mo-menu-tab-outlet-prices')),
    ];

    final header = PageHeader(
      title: 'Menu',
      actions: [
        if (phone)
          PopupMenuButton<String>(
            key: const ValueKey('menu-links'),
            tooltip: 'Menu setup',
            color: context.pos.card,
            icon: const Icon(Icons.more_horiz),
            onSelected: (route) => context.go(route),
            itemBuilder: (_) => [
              for (final (label, route, key) in links) PopupMenuItem(key: key, value: route, child: Text(label)),
            ],
          )
        else
          for (final (label, route, key) in links)
            AppButton(key: key, label: label, variant: AppButtonVariant.ghost, onPressed: () => context.go(route)),
        AppButton(
          key: const ValueKey('menu-add'),
          label: phone ? 'Add' : 'Add item',
          icon: Icons.add,
          variant: AppButtonVariant.primary,
          onPressed: () => _openEditor(null, categories, taxes),
        ),
      ],
    );

    final body = products.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(message: ApiError.from(e).message, onRetry: _reload),
      data: (all) {
        final rows = _visible(all);
        int count(_MenuFilter f) {
          final keep = _filter;
          _filter = f;
          final n = _visible(all).length;
          _filter = keep;
          return n;
        }

        final editing = _editingId == null
            ? null
            : _editingId!.isEmpty
                ? null
                : all.where((p) => p.id == _editingId).firstOrNull;
        final showEditor = wide && _editingId != null && (_editingId!.isEmpty || editing != null);

        final list = Stack(
          children: [
            Column(
              children: [
                _Toolbar(
                  search: _search,
                  onSearch: () => setState(() {}),
                  filter: _filter,
                  counts: {for (final f in _MenuFilter.values) f: count(f)},
                  onFilter: (f) => setState(() => _filter = f),
                  categories: categories,
                  categoryId: _categoryId,
                  onCategory: (id) => setState(() => _categoryId = id),
                ),
                Expanded(
                  child: rows.isEmpty
                      ? EmptyState(
                          title: all.isEmpty ? 'No items yet' : 'Nothing matches',
                          message: all.isEmpty ? 'Add your first dish or drink.' : 'Try another search or filter.',
                          icon: Icons.restaurant_menu,
                          actionLabel: all.isEmpty ? 'Add item' : 'Clear filters',
                          onAction: all.isEmpty
                              ? () => _openEditor(null, categories, taxes)
                              : () => setState(() {
                                    _search.clear();
                                    _filter = _MenuFilter.all;
                                    _categoryId = null;
                                  }),
                        )
                      : _ProductTable(
                          rows: rows,
                          categories: categories,
                          taxes: taxes,
                          selected: _selected,
                          activeId: showEditor ? _editingId : null,
                          onToggleSelect: (id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id)),
                          onToggleAll: (on) => setState(() {
                            on ? _selected.addAll(rows.map((p) => p.id)) : _selected.removeAll(rows.map((p) => p.id));
                          }),
                          onOpen: (p) => _openEditor(p, categories, taxes),
                          onToggleActive: (p, v) async {
                            try {
                              await ref.read(menuRepositoryProvider).updateProduct(p.id, {'isActive': v});
                            } catch (e) {
                              if (context.mounted) showAppToast(context, ApiError.from(e).message);
                            }
                            _reload();
                          },
                          onImages: (p) => showDialog<void>(
                            context: context,
                            builder: (_) => ProductImagesDialog(productId: p.id, productName: p.name),
                          ),
                          bottomPadding: _selected.isEmpty ? t.spacing.lg : MenuTokens.rowHeight + t.spacing.xl,
                        ),
                ),
              ],
            ),
            if (_selected.isNotEmpty)
              Positioned(
                left: t.spacing.md,
                right: t.spacing.md,
                bottom: t.spacing.md,
                child: Center(
                  child: _BulkBar(
                    count: _selected.length,
                    busy: _busy,
                    all86: all.where((p) => _selected.contains(p.id)).every((p) => p.is86),
                    onClear: () => setState(_selected.clear),
                    onPrice: () => _bulkPrice(all),
                    onTax: () => _bulkPick(
                      title: 'Tax for ${_selected.length} items',
                      options: [(null, 'From category'), for (final c in taxes) (c.id, c.name)],
                      field: 'taxClassId',
                      done: 'Changed tax of',
                      all: all,
                    ),
                    onCategory: () => _bulkPick(
                      title: 'Move ${_selected.length} items to',
                      options: [(null, 'No category'), for (final c in categories) (c.id, c.name)],
                      field: 'categoryId',
                      done: 'Moved',
                      all: all,
                    ),
                    on86: (out) => _bulk(
                      out ? 'Marked 86' : 'Back on sale:',
                      (p) => ref.read(menuRepositoryProvider).set86(p.id, out),
                      all,
                    ),
                  ),
                ),
              ),
          ],
        );

        if (!showEditor) return list;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: list),
            VerticalDivider(width: 1, color: context.pos.cardBorder),
            SizedBox(
              width: MenuTokens.editorWidth,
              child: MenuItemEditor(
                key: ValueKey('menu-editor-${_editingId!}'),
                product: editing,
                categories: categories,
                taxClasses: taxes,
                onClose: () => setState(() => _editingId = null),
                onSaved: () {
                  setState(() => _editingId = null);
                  _reload();
                  showAppToast(context, editing == null ? 'Item added' : 'Saved');
                },
                onOpenFull: editing == null ? null : () => context.go('/menu/products/${editing.id}'),
              ),
            ),
          ],
        );
      },
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, Expanded(child: body)],
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.search,
    required this.onSearch,
    required this.filter,
    required this.counts,
    required this.onFilter,
    required this.categories,
    required this.categoryId,
    required this.onCategory,
  });

  final TextEditingController search;
  final VoidCallback onSearch;
  final _MenuFilter filter;
  final Map<_MenuFilter, int> counts;
  final ValueChanged<_MenuFilter> onFilter;
  final List<MenuCategory> categories;
  final String? categoryId;
  final ValueChanged<String?> onCategory;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final segments = AppSegmentedBar(
      segments: [
        for (final (f, label) in [
          (_MenuFilter.all, 'All'),
          (_MenuFilter.onSale, narrow ? 'On' : 'On sale'),
          (_MenuFilter.off, 'Off'),
          (_MenuFilter.out86, '86'),
        ])
          AppSegment(
            key: ValueKey('menu-filter-${f.name}'),
            label: '$label ${counts[f] ?? 0}',
            selected: filter == f,
            onTap: () => onFilter(f),
          ),
      ],
    );
    final searchField = AppTextField(
      key: const ValueKey('menu-search'),
      label: '',
      hint: 'Search items',
      controller: search,
      prefix: const Icon(Icons.search),
      onChanged: (_) => onSearch(),
    );
    final category = AppSelect<String?>(
      label: '',
      value: categoryId,
      items: [
        const AppSelectItem(null, 'All categories'),
        for (final c in categories) AppSelectItem(c.id, c.name),
      ],
      onChanged: onCategory,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < MenuTokens.tableBreakpoint) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                segments,
                SizedBox(height: t.spacing.sm),
                Row(
                  children: [
                    Expanded(flex: 3, child: searchField),
                    SizedBox(width: t.spacing.sm),
                    Expanded(flex: 2, child: category),
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: segments),
              SizedBox(width: t.spacing.md),
              SizedBox(width: MenuTokens.categoryColumn + MenuTokens.priceColumn, child: searchField),
              SizedBox(width: t.spacing.sm),
              SizedBox(width: MenuTokens.categoryColumn + t.spacing.lg, child: category),
            ],
          );
        },
      ),
    );
  }
}

class _ProductTable extends StatelessWidget {
  const _ProductTable({
    required this.rows,
    required this.categories,
    required this.taxes,
    required this.selected,
    required this.activeId,
    required this.onToggleSelect,
    required this.onToggleAll,
    required this.onOpen,
    required this.onToggleActive,
    required this.onImages,
    required this.bottomPadding,
  });

  final List<MenuProduct> rows;
  final List<MenuCategory> categories;
  final List<TaxClass> taxes;
  final Set<String> selected;
  final String? activeId;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<bool> onToggleAll;
  final ValueChanged<MenuProduct> onOpen;
  final void Function(MenuProduct, bool) onToggleActive;
  final ValueChanged<MenuProduct> onImages;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final catName = {for (final c in categories) c.id: c.name};
    final taxName = {for (final c in taxes) c.id: c.name};
    final allOn = rows.every((p) => selected.contains(p.id));
    final someOn = rows.any((p) => selected.contains(p.id));
    final muted = text.labelMedium?.copyWith(color: t.color.content.secondary);

    return LayoutBuilder(builder: (context, c) {
      final full = c.maxWidth >= MenuTokens.tableBreakpoint;
      Widget headerCell(String label, double width, {TextAlign align = TextAlign.start}) =>
          SizedBox(width: width, child: Text(label, style: muted, textAlign: align));
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.pos.card,
            borderRadius: BorderRadius.circular(t.radius.lg),
            border: Border.all(color: context.pos.cardBorder),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radius.lg),
            child: Column(
              children: [
                SizedBox(
                  height: MenuTokens.rowHeight,
                  child: Row(
                    children: [
                      Checkbox(
                        key: const ValueKey('menu-select-all'),
                        tristate: true,
                        value: allOn ? true : (someOn ? null : false),
                        onChanged: (_) => onToggleAll(!allOn),
                      ),
                      SizedBox(width: t.spacing.lg),
                      Expanded(child: Text('Item', style: muted)),
                      if (full) headerCell('Category', MenuTokens.categoryColumn),
                      if (full) ...[
                        headerCell('Price', MenuTokens.priceColumn, align: TextAlign.end),
                        SizedBox(width: t.spacing.md),
                        headerCell('Tax', MenuTokens.taxColumn),
                        SizedBox(width: MenuTokens.statusColumn, child: Text('On sale', style: muted, textAlign: TextAlign.center)),
                      ] else ...[
                        Text('Price · On sale', style: muted),
                        SizedBox(width: t.spacing.md),
                      ],
                    ],
                  ),
                ),
                Divider(height: 1, color: context.pos.cardBorder),
                Expanded(
                  child: ListView.separated(
                    padding: EdgeInsets.only(bottom: bottomPadding),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: context.pos.cardBorder),
                    itemBuilder: (context, i) {
                      final p = rows[i];
                      final isSel = selected.contains(p.id);
                      final prices = p.variants.isEmpty ? [p.price] : [for (final v in p.variants) v.price];
                      final cat = p.categoryId == null ? '—' : (catName[p.categoryId] ?? '—');
                      final tax = p.taxClassId == null ? 'From category' : (taxName[p.taxClassId] ?? '—');
                      return Material(
                        color: p.id == activeId || isSel ? context.ext.accentSubtle : Colors.transparent,
                        child: InkWell(
                          key: ValueKey('menu-row-${p.id}'),
                          onTap: () => onOpen(p),
                          onLongPress: () => onToggleSelect(p.id),
                          child: SizedBox(
                            height: MenuTokens.rowHeight,
                            child: Row(
                              children: [
                                Checkbox(
                                  key: ValueKey('menu-select-${p.id}'),
                                  value: isSel,
                                  onChanged: (_) => onToggleSelect(p.id),
                                ),
                                FoodDot(type: parseFoodType(p.foodType)),
                                SizedBox(width: t.spacing.sm),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              p.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.bodyLarge?.copyWith(
                                                fontWeight: FontWeight.w600,
                                                color: p.isActive ? null : t.color.content.muted,
                                              ),
                                            ),
                                          ),
                                          if (p.is86) ...[
                                            SizedBox(width: t.spacing.xs),
                                            const StatusBadge(label: '86', tone: StatusTone.danger),
                                          ],
                                        ],
                                      ),
                                      if ((!full && p.categoryId != null) || p.variants.length > 1)
                                        Text(
                                          [
                                            if (!full && p.categoryId != null) cat,
                                            if (p.variants.length > 1) '${p.variants.length} sizes',
                                          ].join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text.bodySmall?.copyWith(color: t.color.content.secondary),
                                        ),
                                    ],
                                  ),
                                ),
                                if (full)
                                  SizedBox(
                                    width: MenuTokens.categoryColumn,
                                    child: Text(cat, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium),
                                  ),
                                SizedBox(
                                  width: full ? MenuTokens.priceColumn : null,
                                  child: Text(
                                    priceRangeText(prices),
                                    textAlign: TextAlign.end,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontFeatures: kTabularFigures),
                                  ),
                                ),
                                if (full) ...[
                                  SizedBox(width: t.spacing.md),
                                  SizedBox(
                                    width: MenuTokens.taxColumn,
                                    child: Text(
                                      tax,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyMedium?.copyWith(
                                        color: p.taxClassId == null ? t.color.content.secondary : null,
                                      ),
                                    ),
                                  ),
                                ],
                                SizedBox(
                                  width: full ? MenuTokens.statusColumn : null,
                                  child: Row(
                                    mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Switch(
                                        key: ValueKey('menu-active-${p.id}'),
                                        value: p.isActive,
                                        onChanged: (v) => onToggleActive(p, v),
                                      ),
                                      if (full)
                                        AppIconButton(
                                          icon: Icons.photo_library_outlined,
                                          tooltip: 'Photos',
                                          onPressed: () => onImages(p),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _BulkBar extends StatelessWidget {
  const _BulkBar({
    required this.count,
    required this.busy,
    required this.all86,
    required this.onClear,
    required this.onPrice,
    required this.onTax,
    required this.onCategory,
    required this.on86,
  });

  final int count;
  final bool busy;
  final bool all86;
  final VoidCallback onClear;
  final VoidCallback onPrice;
  final VoidCallback onTax;
  final VoidCallback onCategory;
  final ValueChanged<bool> on86;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final actions = [
      AppButton(key: const ValueKey('menu-bulk-price'), label: 'Change price', icon: Icons.currency_rupee, onPressed: busy ? null : onPrice),
      AppButton(key: const ValueKey('menu-bulk-tax'), label: 'Tax', icon: Icons.percent, onPressed: busy ? null : onTax),
      AppButton(key: const ValueKey('menu-bulk-category'), label: 'Category', icon: Icons.folder_outlined, onPressed: busy ? null : onCategory),
      AppButton(
        key: const ValueKey('menu-bulk-86'),
        label: all86 ? 'Back on sale' : 'Mark 86',
        icon: all86 ? Icons.check_circle_outline : Icons.block,
        variant: all86 ? AppButtonVariant.secondary : AppButtonVariant.danger,
        onPressed: busy ? null : () => on86(!all86),
      ),
    ];
    return ConstrainedBox(
      key: const ValueKey('menu-bulk-bar'),
      constraints: const BoxConstraints(maxWidth: MenuTokens.bulkBarMaxWidth),
      child: Material(
        color: context.pos.card,
        elevation: t.elevation.lg,
        borderRadius: BorderRadius.circular(t.radius.lg),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(t.radius.lg),
            border: Border.all(color: t.color.border.accent),
          ),
          child: Row(
            children: [
              AppIconButton(key: const ValueKey('menu-bulk-clear'), icon: Icons.close, tooltip: 'Clear selection', onPressed: onClear),
              Text('$count selected', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              SizedBox(width: t.spacing.md),
              if (busy) ...[
                const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: t.spacing.md),
              ],
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Row(
                    children: [
                      for (final a in actions) Padding(padding: EdgeInsets.only(left: t.spacing.xs), child: a),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PriceChange {
  const _PriceChange(this.percent, this.value);
  final bool percent;
  final double value;
}

/// Asks for a new price or a percent change for the selected items.
class _PriceDialog extends StatefulWidget {
  const _PriceDialog();
  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  bool _percent = true;
  final _value = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _apply() {
    final v = double.tryParse(_value.text.trim());
    if (v == null || (!_percent && v < 0) || (_percent && v <= -100)) {
      setState(() => _error = 'Enter a valid number');
      return;
    }
    Navigator.pop(context, _PriceChange(_percent, v));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      backgroundColor: context.pos.card,
      title: const Text('Change price'),
      content: SizedBox(
        width: MenuTokens.editorWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSegmentedBar(
              segments: [
                AppSegment(key: const ValueKey('menu-price-percent'), label: 'Change by %', selected: _percent, onTap: () => setState(() => _percent = true)),
                AppSegment(key: const ValueKey('menu-price-set'), label: 'Set price', selected: !_percent, onTap: () => setState(() => _percent = false)),
              ],
            ),
            SizedBox(height: t.spacing.md),
            AppTextField(
              key: const ValueKey('menu-price-value'),
              label: _percent ? 'Percent (use −5 to lower)' : 'New price (₹)',
              controller: _value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),

              errorText: _error,
              onSubmitted: (_) => _apply(),
            ),
            SizedBox(height: t.spacing.xs),
            Text(
              _percent ? 'Sizes change by the same percent.' : 'Every size gets this price.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: t.color.content.secondary),
            ),
          ],
        ),
      ),
      actions: [
        AppButton(label: 'Cancel', variant: AppButtonVariant.ghost, onPressed: () => Navigator.pop(context)),
        AppButton(key: const ValueKey('menu-price-apply'), label: 'Apply', variant: AppButtonVariant.primary, onPressed: _apply),
      ],
    );
  }
}
