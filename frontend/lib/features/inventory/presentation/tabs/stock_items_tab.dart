import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/api_error.dart';
import '../../../../core/ui/ui.dart';
import '../../data/inventory_models.dart';
import '../../data/inventory_repository.dart';
import '../widgets/ink_widgets.dart';
import '../widgets/stock_item_panel.dart';
import '../widgets/stock_status_badge.dart';
import 'locations_tab.dart';

enum StockFilter { all, belowPar, out, liquor, expiring, variance }

bool stockMatches(StockItemRow r, StockFilter f) => switch (f) {
      StockFilter.all => true,
      StockFilter.belowPar => r.status == StockStatus.belowPar,
      StockFilter.out => stockDisplayStatus(r) == kStockOut || r.status == StockStatus.negative,
      StockFilter.liquor => r.isLiquor,
      StockFilter.expiring => r.status == StockStatus.expires,
      StockFilter.variance => r.status == StockStatus.variance,
    };

/// Inventory > Stock: filter pills with counts, location and search, a clean
/// table and the item detail beside it (a sheet on phones).
class StockItemsTab extends ConsumerStatefulWidget {
  const StockItemsTab({super.key});

  @override
  ConsumerState<StockItemsTab> createState() => _StockItemsTabState();
}

class _StockItemsTabState extends ConsumerState<StockItemsTab> {
  static const _labels = {
    StockFilter.all: 'All',
    StockFilter.belowPar: 'Below par',
    StockFilter.out: 'Out',
    StockFilter.liquor: 'Liquor',
    StockFilter.expiring: 'Expiring',
    StockFilter.variance: 'Variance',
  };

  String? _locationId;
  StockFilter _filter = StockFilter.all;
  final _search = TextEditingController();
  String? _selectedId;
  bool _panelClosed = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(StockItemRow r, bool wide) async {
    if (wide) {
      setState(() {
        _selectedId = r.id;
        _panelClosed = false;
      });
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pos.card,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: 0.9,
        child: StockItemPanel(row: r, onClose: () => Navigator.pop(sheet)),
      ),
    );
  }

  Future<void> _manageLocations() => showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          backgroundColor: context.pos.card,
          insetPadding: EdgeInsets.all(context.tokens.spacing.md),
          child: SizedBox(
            width: 900,
            height: 640,
            child: Padding(
              padding: EdgeInsets.all(context.tokens.spacing.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text('Locations',
                        style: Theme.of(dialog).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  AppIconButton(icon: Icons.close, tooltip: 'Close', onPressed: () => Navigator.pop(dialog)),
                ]),
                const Expanded(child: LocationsTab()),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= BackOfficeTokens.sideBreakpoint;
    final locations = ref.watch(inventoryLocationsProvider).valueOrNull ?? const <LocationView>[];
    final filter = (locationId: _locationId, status: null, liquor: false);
    final async = ref.watch(stockItemsProvider(filter));
    final all = async.valueOrNull ?? const <StockItemRow>[];
    final q = _search.text.trim().toLowerCase();
    final searched = [for (final r in all) if (q.isEmpty || r.name.toLowerCase().contains(q)) r];
    final rows = [for (final r in searched) if (stockMatches(r, _filter)) r];
    final selected = all.where((r) => r.id == _selectedId).firstOrNull ?? (wide && !_panelClosed ? rows.firstOrNull : null);
    final showPanel = wide && selected != null;

    final pills = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final f in StockFilter.values)
          Padding(
            padding: EdgeInsets.only(right: t.spacing.xs),
            child: FilterPill(
              key: ValueKey('stock-filter-${f.name}'),
              label: '${_labels[f]} ${searched.where((r) => stockMatches(r, f)).length}',
              selected: _filter == f,
              onSelected: () => setState(() => _filter = f),
            ),
          ),
      ]),
    );

    final controls = Row(children: [
      Expanded(
        child: AppSelect<String>(
          label: '',
          value: _locationId ?? '',
          items: [
            const AppSelectItem('', 'All locations'),
            for (final l in locations) AppSelectItem(l.id, l.name),
          ],
          onChanged: (v) => setState(() => _locationId = (v == null || v.isEmpty) ? null : v),
        ),
      ),
      SizedBox(width: t.spacing.sm),
      Expanded(
        child: AppTextField(
          key: const ValueKey('stock-search'),
          label: '',
          hint: 'Search items',
          controller: _search,
          prefix: const Icon(Icons.search),
          onChanged: (_) => setState(() {}),
        ),
      ),
      AppIconButton(
        key: const ValueKey('stock-locations'),
        icon: Icons.place_outlined,
        tooltip: 'Manage locations',
        onPressed: _manageLocations,
      ),
    ]);

    Widget table() {
      if (async.isLoading && !async.hasValue) return const Center(child: CircularProgressIndicator());
      if (async.hasError && !async.hasValue) {
        return ErrorState(
          message: ApiError.from(async.error!).message,
          onRetry: () => ref.invalidate(stockItemsProvider(filter)),
        );
      }
      if (rows.isEmpty) {
        return const EmptyState(
          title: 'No stock items match',
          message: 'Try another location or filter, or add a new stock item.',
          icon: Icons.inventory_2_outlined,
        );
      }
      return LayoutBuilder(builder: (context, c) {
        final full = c.maxWidth >= 560;
        final muted = text.labelMedium?.copyWith(color: t.color.content.secondary);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: context.pos.card,
            borderRadius: BorderRadius.circular(t.radius.lg),
            border: Border.all(color: context.pos.cardBorder),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(t.radius.lg),
            child: Column(children: [
              if (full)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
                  child: Row(children: [
                    Expanded(child: Text('ITEM', style: muted)),
                    SizedBox(width: BackOfficeTokens.qtyColumn, child: Text('ON HAND', style: muted, textAlign: TextAlign.end)),
                    SizedBox(width: BackOfficeTokens.qtyColumn, child: Text('PAR', style: muted, textAlign: TextAlign.end)),
                    SizedBox(width: t.spacing.md),
                    SizedBox(width: BackOfficeTokens.statusColumn, child: Text('STATUS', style: muted)),
                  ]),
                ),
              if (full) Divider(height: 1, color: context.pos.cardBorder),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: context.pos.cardBorder),
                  itemBuilder: (context, i) {
                    final r = rows[i];
                    final sub = full
                        ? (r.categoryName ?? (r.isLiquor ? 'Liquor' : ''))
                        : '${r.onHandDisplay} · par ${r.parDisplay}';
                    return Material(
                      color: r.id == selected?.id && showPanel ? context.ext.accentSubtle : Colors.transparent,
                      child: InkWell(
                        key: ValueKey('stock-row-${r.id}'),
                        onTap: () => _open(r, wide),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: BackOfficeTokens.rowHeight),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
                            child: Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(r.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                                  if (sub.isNotEmpty)
                                    Text(sub,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
                                ]),
                              ),
                              if (full) ...[
                                SizedBox(
                                  width: BackOfficeTokens.qtyColumn,
                                  child: Text(r.onHandDisplay,
                                      textAlign: TextAlign.end,
                                      style: text.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600, fontFeatures: kTabularFigures)),
                                ),
                                SizedBox(
                                  width: BackOfficeTokens.qtyColumn,
                                  child: Text(r.parDisplay,
                                      textAlign: TextAlign.end,
                                      style: text.bodyMedium?.copyWith(
                                          color: t.color.content.secondary, fontFeatures: kTabularFigures)),
                                ),
                                SizedBox(width: t.spacing.md),
                                SizedBox(
                                  width: BackOfficeTokens.statusColumn,
                                  child: Align(alignment: Alignment.centerLeft, child: StockStatusBadge.forRow(r)),
                                ),
                              ] else
                                StockStatusBadge.forRow(r),
                            ]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      });
    }

    final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      pills,
      SizedBox(height: t.spacing.sm),
      controls,
      SizedBox(height: t.spacing.sm),
      Expanded(child: table()),
    ]);

    if (!showPanel) return list;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: list),
      SizedBox(width: t.spacing.md),
      SizedBox(
        width: BackOfficeTokens.detailWidth,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(t.radius.lg),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(t.radius.lg),
              border: Border.all(color: context.pos.cardBorder),
            ),
            child: StockItemPanel(
              key: ValueKey('stock-panel-${selected.id}'),
              row: selected,
              onClose: () => setState(() {
                _selectedId = null;
                _panelClosed = true;
              }),
            ),
          ),
        ),
      ),
    ]);
  }
}
