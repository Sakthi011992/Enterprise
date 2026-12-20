import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/inventory_repository.dart';
import '../data/json_read.dart';
import 'log_wastage_sheet.dart';
import 'tabs/kegs_tab.dart';
import 'tabs/stock_counts_tab.dart';
import 'tabs/stock_items_tab.dart';
import 'tabs/transfers_tab.dart';
import 'tabs/variance_tab.dart';
import 'tabs/wastage_tab.dart';
import 'widgets/ink_widgets.dart';

enum _View { stock, movements, counts }

enum _Movement { transfers, wastage, variance, kegs }

/// Menu & stock > Inventory. Stat tiles, then three views: Stock (list with
/// detail beside it), Movements (transfers, wastage, variance, kegs) and
/// Counts. Locations open from the Stock view.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  _View _view = _View.stock;
  _Movement _movement = _Movement.transfers;

  Future<void> _logWastage() async {
    final saved = await showLogWastageSheet(context);
    if (saved && mounted) {
      ref.invalidate(wastageProvider);
      ref.invalidate(inventorySummaryProvider);
      showAppToast(context, 'Wastage logged');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final canCount = can(ref, Perm.stockCount, AccessLevel.edit);
    final summary = ref.watch(inventorySummaryProvider);
    final phone = MediaQuery.sizeOf(context).width < 600;

    final stats = summary.when(
      loading: () => const SizedBox(height: 96, child: DelayedSkeleton(child: SkeletonList(rows: 1))),
      error: (e, _) => InlineAlert(message: ApiError.from(e).message),
      data: (s) {
        final pour = decimalValue(s.pourPercent);
        return AppStatGrid(tiles: [
          AppStatTile(key: const ValueKey('inv-stat-value'), label: 'Stock value', value: formatWire(s.stockValue)),
          AppStatTile(
            key: const ValueKey('inv-stat-below'),
            label: 'Below par',
            value: '${s.belowParCount} items',
            tone: s.belowParCount > 0 ? StatusTone.warning : null,
            captionIcon: s.belowParCount > 0 ? Icons.warning_amber_rounded : null,
            caption: s.belowParCount > 0 ? 'Reorder soon' : 'All above par',
          ),
          if (!phone) ...[
            AppStatTile(label: 'Pour cost · 7 days', value: '${pour.toStringAsFixed(1)}%'),
            AppStatTile(label: 'Liquor variance · 7 days', value: formatWire(s.liquorVarianceValue)),
          ],
        ]);
      },
    );

    final viewBar = AppSegmentedBar(
      segments: [
        for (final (v, label) in const [
          (_View.stock, 'Stock'),
          (_View.movements, 'Movements'),
          (_View.counts, 'Counts'),
        ])
          AppSegment(
            key: ValueKey('inv-view-${v.name}'),
            label: label,
            selected: _view == v,
            onTap: () => setState(() => _view = v),
          ),
      ],
    );

    final Widget body = switch (_view) {
      _View.stock => const StockItemsTab(),
      _View.counts => const StockCountsTab(),
      _View.movements => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (m, label) in const [
                (_Movement.transfers, 'Transfers'),
                (_Movement.wastage, 'Wastage'),
                (_Movement.variance, 'Variance'),
                (_Movement.kegs, 'Kegs & empties'),
              ])
                Padding(
                  padding: EdgeInsets.only(right: t.spacing.xs),
                  child: FilterPill(
                    key: ValueKey('inv-move-${m.name}'),
                    label: label,
                    selected: _movement == m,
                    onSelected: () => setState(() => _movement = m),
                  ),
                ),
            ]),
          ),
          SizedBox(height: t.spacing.sm),
          Expanded(
            child: switch (_movement) {
              _Movement.transfers => const TransfersTab(),
              _Movement.wastage => const WastageTab(),
              _Movement.variance => const VarianceTab(),
              _Movement.kegs => const KegsTab(),
            },
          ),
        ]),
    };

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: phone && canCount && _view == _View.stock
          ? FloatingActionButton.extended(
              key: const ValueKey('inv-count-fab'),
              onPressed: () => context.go('/stock-count'),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Count'),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Inventory',
            actions: [
              if (canCount && !phone)
                AppButton(
                  key: const ValueKey('inv-log-wastage'),
                  label: 'Log wastage',
                  icon: Icons.delete_sweep_outlined,
                  onPressed: _logWastage,
                ),
              if (canCount && !phone)
                AppButton(
                  key: const ValueKey('inv-start-count'),
                  label: 'Start count',
                  icon: Icons.fact_check_outlined,
                  onPressed: () => context.go('/stock-count'),
                ),
              if (canCount && phone)
                AppIconButton(
                  key: const ValueKey('inv-log-wastage'),
                  icon: Icons.delete_sweep_outlined,
                  tooltip: 'Log wastage',
                  onPressed: _logWastage,
                ),
              if (canCount)
                AppButton(
                  key: const ValueKey('inv-add-item'),
                  label: phone ? 'Add' : 'Add item',
                  icon: Icons.add,
                  variant: AppButtonVariant.primary,
                  onPressed: () => context.go('/inventory/items/new'),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                viewBar,
                SizedBox(height: t.spacing.sm),
                if (_view == _View.stock) ...[stats, SizedBox(height: t.spacing.sm)],
                Expanded(child: body),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
