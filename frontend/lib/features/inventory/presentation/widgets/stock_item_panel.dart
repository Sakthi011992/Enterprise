import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/auth/api_error.dart';
import '../../../../core/ui/ui.dart';
import '../../../pos/presentation/pos_format.dart';
import '../../data/inventory_models.dart';
import '../../data/inventory_repository.dart';
import '../../data/json_read.dart';
import '../tabs/transfers_tab.dart';
import 'stock_status_badge.dart';

/// One peg is 30 ml in India.
const int kPegMl = 30;

/// Full detail of one stock item (levels, last purchase rate).
final stockItemDetailProvider = FutureProvider.autoDispose.family<StockItemDetail, String>(
  (ref, id) => ref.watch(inventoryRepositoryProvider).stockItem(id),
);

/// Daily use over the last 14 business days, oldest first, in base units.
final stockItemUseProvider = FutureProvider.autoDispose.family<List<num>, String>((ref, id) async {
  final today = DateTime.now();
  String day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final from = today.subtract(const Duration(days: 13));
  final rows = await ref
      .watch(inventoryRepositoryProvider)
      .movements(id, from: day(from), to: day(today), limit: 500);
  return dailyUse(rows, from, 14);
});

/// Sums use (sales, production, wastage, less sale reversals) per business day.
List<num> dailyUse(List<MovementRow> rows, DateTime from, int days) {
  final start = DateTime(from.year, from.month, from.day);
  final out = List<num>.filled(days, 0);
  for (final m in rows) {
    final used = switch (m.type) {
      'SALE' || 'PRODUCTION_OUT' || 'WASTAGE' => true,
      'SALE_REVERSAL' => true,
      _ => false,
    };
    if (!used) continue;
    final d = DateTime.tryParse(m.businessDate);
    if (d == null) continue;
    final i = DateTime(d.year, d.month, d.day).difference(start).inDays;
    if (i < 0 || i >= days) continue;
    // Outflows are negative on the wire; a sale reversal is positive.
    out[i] += -decimalValue(m.qty);
  }
  return [for (final v in out) math.max(0, v)];
}

/// Splits a liquor quantity in ml into full bottles and open pegs.
({int bottles, int pegs}) bottlesAndPegs(num onHandMl, num bottleMl) {
  if (bottleMl <= 0 || onHandMl <= 0) return (bottles: 0, pegs: 0);
  final bottles = (onHandMl / bottleMl).floor();
  final rest = onHandMl - bottles * bottleMl;
  return (bottles: bottles, pegs: (rest / kPegMl).floor());
}

/// Detail of the selected stock item, beside the list on wide screens and in a
/// sheet on phones: on hand (bottles + open pegs for liquor), 14-day use, par,
/// cost, last received, and Adjust / Transfer / Reorder.
class StockItemPanel extends ConsumerWidget {
  const StockItemPanel({super.key, required this.row, this.onClose});

  final StockItemRow row;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final detail = ref.watch(stockItemDetailProvider(row.id));
    final use = ref.watch(stockItemUseProvider(row.id));
    final split = row.isLiquor && row.baseUnit == BaseUnits.ml ? bottlesAndPegs(row.onHandQty, row.packSize) : null;
    final perDay = (use.valueOrNull ?? const <num>[]).fold<num>(0, (a, b) => a + b) / 14;

    String inUnits(num v) {
      if (row.baseUnit == BaseUnits.ml && row.packSize > 0 && row.isLiquor) {
        return '${(v / row.packSize).toStringAsFixed(1)} ${row.packName}';
      }
      final unit = switch (row.baseUnit) {
        BaseUnits.g => v >= 1000 ? 'kg' : 'g',
        BaseUnits.ml => v >= 1000 ? 'L' : 'ml',
        _ => row.packName,
      };
      final shown = (row.baseUnit != BaseUnits.pc && v >= 1000) ? v / 1000 : v;
      return '${shown.toStringAsFixed(shown < 10 ? 1 : 0)} $unit';
    }

    Widget line(String label, String value) => Padding(
          padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
          child: Row(children: [
            Expanded(child: Text(label, style: text.bodyMedium?.copyWith(color: t.color.content.secondary))),
            Text(value, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontFeatures: kTabularFigures)),
          ]),
        );

    final lastRate = detail.valueOrNull?.lastPurchaseRate;
    return Material(
      color: context.pos.card,
      child: ListView(
        padding: EdgeInsets.all(t.spacing.md),
        children: [
          Row(children: [
            Expanded(
              child: Text(row.name, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            StockStatusBadge.forRow(row),
            if (onClose != null) AppIconButton(icon: Icons.close, tooltip: 'Close', onPressed: onClose),
          ]),
          if (row.categoryName != null)
            Text(row.categoryName!, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.md),
          Row(children: [
            if (split != null) ...[
              Expanded(child: _Big(label: 'Bottles', value: '${split.bottles}')),
              SizedBox(width: t.spacing.sm),
              Expanded(child: _Big(label: 'Open pegs ($kPegMl ml)', value: '${split.pegs}')),
            ] else
              Expanded(child: _Big(label: 'On hand', value: row.onHandDisplay)),
          ]),
          SizedBox(height: t.spacing.md),
          Row(children: [
            Expanded(child: Text('Used · last 14 days', style: text.labelLarge)),
            if (use.hasValue)
              Text('avg ${inUnits(perDay)}/day', style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
          ]),
          SizedBox(height: t.spacing.xs),
          SizedBox(
            height: BackOfficeTokens.useChartHeight,
            child: use.when(
              loading: () => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
              error: (e, _) => Text(ApiError.from(e).message, style: text.bodySmall),
              data: (values) => values.every((v) => v == 0)
                  ? Center(
                      child: Text('No use in the last 14 days',
                          style: text.bodySmall?.copyWith(color: t.color.content.muted)),
                    )
                  : Semantics(
                      label: 'Used in the last 14 days, average ${inUnits(perDay)} a day',
                      child: CustomPaint(
                        key: const ValueKey('stock-use-chart'),
                        size: Size.infinite,
                        painter: _UseLine(values, context.ext.onAccentSubtle, t.color.border.subtle),
                      ),
                    ),
            ),
          ),
          SizedBox(height: t.spacing.sm),
          Divider(color: context.pos.cardBorder),
          line('Par level', row.parDisplay.isEmpty ? '—' : row.parDisplay),
          line('Unit cost', row.unitCostDisplay.isEmpty ? '—' : row.unitCostDisplay),
          line('Stock value', formatWire(row.value)),
          line('Last bought at', lastRate == null ? '—' : formatWire(lastRate)),
          if (detail.valueOrNull?.preferredVendor != null) line('Vendor', detail.valueOrNull!.preferredVendor!.name),
          if ((detail.valueOrNull?.levels.length ?? 0) > 1) ...[
            SizedBox(height: t.spacing.sm),
            Text('By location', style: text.labelLarge),
            for (final l in detail.valueOrNull!.levels) line(l.locationName, l.onHandDisplay),
          ],
          SizedBox(height: t.spacing.md),
          Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: [
            AppButton(
              key: const ValueKey('stock-panel-adjust'),
              label: 'Adjust',
              icon: Icons.tune,
              onPressed: () => context.go('/inventory/items/${row.id}'),
            ),
            AppButton(
              key: const ValueKey('stock-panel-transfer'),
              label: 'Transfer',
              icon: Icons.swap_horiz,
              onPressed: () async {
                final saved = await showTransferDialog(context);
                if (saved == true) {
                  ref.invalidate(transfersProvider);
                  ref.invalidate(inventorySummaryProvider);
                }
              },
            ),
            AppButton(
              key: const ValueKey('stock-panel-reorder'),
              label: 'Reorder',
              icon: Icons.local_shipping_outlined,
              variant: AppButtonVariant.primary,
              onPressed: () => context.go('/procurement/reorder'),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.sunk,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: text.labelSmall?.copyWith(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, fontFeatures: kTabularFigures)),
        ),
      ]),
    );
  }
}

class _UseLine extends CustomPainter {
  _UseLine(this.values, this.color, this.base);
  final List<num> values;
  final Color color;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = values.fold<num>(0, (a, b) => a > b ? a : b);
    canvas.drawLine(Offset(0, size.height - 1), Offset(size.width, size.height - 1), Paint()..color = base);
    if (maxV <= 0 || values.length < 2) return;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - 2 - (size.height - 6) * (values[i] / maxV);
      i == 0 ? path.moveTo(x, y.toDouble()) : path.lineTo(x, y.toDouble());
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = ChartTokens.lineWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _UseLine old) => old.values != values || old.color != color;
}
