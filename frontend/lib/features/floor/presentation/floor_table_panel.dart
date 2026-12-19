// The selected table's panel on the floor plan (Dec 2026 redesign, option B).
// A side panel on tablet and web, a bottom sheet on a phone. For a table with
// an open order: items, total, Open bill, Move and Pay (2 taps from the floor
// to the bill or to payment). For an empty table: bookings, Start order and
// the manual status buttons.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/data/pos_models.dart';
import '../../pos/data/pos_repository.dart';
import '../../pos/presentation/dialogs/transfer_dialog.dart';
import '../../pos/presentation/pos_format.dart';
import '../../reservations/data/reservation_models.dart';
import '../../reservations/domain/reservation_rules.dart';
import '../data/floor_repository.dart';
import '../domain/floor_stats.dart';
import '../domain/table_status.dart';
import 'floor_map.dart';

/// The open order behind a table, for the panel's item list.
final floorOrderProvider = FutureProvider.autoDispose.family<OrderView, String>(
  (ref, orderId) => ref.watch(posRepositoryProvider).order(orderId),
);

class FloorTablePanel extends ConsumerWidget {
  const FloorTablePanel({
    super.key,
    required this.table,
    required this.now,
    required this.canChangeStatus,
    required this.onStatus,
    required this.onMoved,
    this.onClose,
    this.seatable,
    this.onSeat,
  });

  final FloorTable table;
  final DateTime now;
  final bool canChangeStatus;
  final ValueChanged<String> onStatus;

  /// Called after the order was moved to another table.
  final VoidCallback onMoved;

  /// Side panel only: the close button. The bottom sheet closes by dragging.
  final VoidCallback? onClose;

  /// Booking assigned to this table within the next hour (Phase 6).
  final Reservation? seatable;
  final ValueChanged<Reservation>? onSeat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final style = tileStyle(table, now);
    final order = table.order;
    final minutes = minutesOpen(table, now);

    return Column(
      key: const ValueKey('floor-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text('Table ${table.name}', style: text.titleLarge)),
            if (order?.waiterName != null) ...[
              ServerDot(name: order!.waiterName!),
              SizedBox(width: t.spacing.sm),
            ],
            if (onClose != null)
              AppIconButton(icon: Icons.close, tooltip: 'Close panel', onPressed: onClose!),
          ],
        ),
        SizedBox(height: t.spacing.xs),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusBadge(label: style.label, tone: style.tone),
            Text(
              [
                if (order != null) '${order.covers} guests' else '${table.seats} seats',
                if (minutes != null && isSeated(table)) formatMinutes(minutes),
                if (order != null && order.orderNumber.isNotEmpty) 'Order #${order.orderNumber}',
                if (order?.waiterName != null) order!.waiterName!,
              ].join(' · '),
              style: text.bodySmall,
            ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        if (order != null)
          _OrderSection(table: table, order: order, onMoved: onMoved)
        else
          _EmptyTableSection(
            table: table,
            canChangeStatus: canChangeStatus,
            onStatus: onStatus,
            seatable: seatable,
            onSeat: onSeat,
          ),
      ],
    );
  }
}

class _OrderSection extends ConsumerWidget {
  const _OrderSection({required this.table, required this.order, required this.onMoved});

  final FloorTable table;
  final FloorOrder order;
  final VoidCallback onMoved;

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final OrderView view = ref.read(floorOrderProvider(order.id)).valueOrNull ??
        await ref.read(floorOrderProvider(order.id).future);
    if (!context.mounted) return;
    final moved = await showTransferDialog(context, order: view);
    if (moved != null) onMoved();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    final detail = ref.watch(floorOrderProvider(order.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: EdgeInsets.all(t.spacing.md),
          decoration: BoxDecoration(color: pos.sunk, borderRadius: BorderRadius.circular(t.radius.md)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              detail.when(
                skipLoadingOnReload: true,
                loading: () => Padding(
                  padding: EdgeInsets.symmetric(vertical: t.spacing.sm),
                  child: const LinearProgressIndicator(),
                ),
                error: (e, _) => Text(ApiError.from(e).message, style: text.bodySmall),
                data: (view) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in view.liveItems)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  '${item.quantity} × ${item.name}',
                                  if (item.variantName != null && item.variantName!.isNotEmpty) item.variantName!,
                                ].join(' · '),
                                style: text.bodyMedium,
                              ),
                            ),
                            Text(formatWire(item.total, alwaysPaise: true),
                                style: text.bodyMedium?.copyWith(fontFeatures: kTabularFigures)),
                          ],
                        ),
                      ),
                    if (view.liveItems.isEmpty) Text('No items yet', style: text.bodySmall),
                  ],
                ),
              ),
              Divider(height: t.spacing.lg, color: pos.cardBorder),
              Row(
                children: [
                  Expanded(child: Text('Total', style: text.titleLarge)),
                  Text(
                    formatWire(order.grandTotal, alwaysPaise: true),
                    key: const ValueKey('floor-panel-total'),
                    style: text.titleLarge?.copyWith(fontFeatures: kTabularFigures),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.md),
        DensityScope(
          density: AppDensity.pos,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      key: const ValueKey('floor-open-bill'),
                      label: 'Open bill',
                      icon: Icons.receipt_long_outlined,
                      variant: AppButtonVariant.soft,
                      onPressed: () => context.go('/pos/${order.id}'),
                    ),
                  ),
                  SizedBox(width: t.spacing.sm),
                  Expanded(
                    child: AppButton(
                      key: const ValueKey('floor-move'),
                      label: 'Move',
                      icon: Icons.swap_horiz,
                      variant: AppButtonVariant.secondary,
                      onPressed: () => _move(context, ref),
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.spacing.sm),
              AppButton(
                key: const ValueKey('floor-pay'),
                label: 'Pay ${formatWire(order.grandTotal, alwaysPaise: true)}',
                icon: Icons.payments_outlined,
                variant: AppButtonVariant.primary,
                onPressed: () => context.go('/pos/${order.id}/pay'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyTableSection extends StatelessWidget {
  const _EmptyTableSection({
    required this.table,
    required this.canChangeStatus,
    required this.onStatus,
    this.seatable,
    this.onSeat,
  });

  final FloorTable table;
  final bool canChangeStatus;
  final ValueChanged<String> onStatus;
  final Reservation? seatable;
  final ValueChanged<Reservation>? onSeat;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    return DensityScope(
      density: AppDensity.pos,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (seatable != null) ...[
            Text(reservationTableLabel(seatable!), key: const ValueKey('floor-booking-label'), style: text.bodyMedium),
            SizedBox(height: t.spacing.xs),
            AppButton(
              key: const ValueKey('floor-seat-reservation'),
              label: AppLocalizations.of(context).res_floor_seat_reservation,
              icon: Icons.event_seat_outlined,
              variant: AppButtonVariant.soft,
              onPressed: () => onSeat?.call(seatable!),
            ),
            SizedBox(height: t.spacing.sm),
          ],
          AppButton(
            key: const ValueKey('floor-start-order'),
            label: 'Start order',
            icon: Icons.add,
            variant: AppButtonVariant.primary,
            onPressed: () => context.go('/pos?tableId=${table.id}'),
          ),
          if (canChangeStatus) ...[
            SizedBox(height: t.spacing.md),
            Text('Set status', style: text.labelLarge),
            SizedBox(height: t.spacing.xs),
            AppSegmentedBar(
              key: const ValueKey('floor-status-bar'),
              minSegmentWidth: PosTokens.tillTarget,
              segments: [
                for (final s in manualTableStatuses)
                  AppSegment(
                    key: ValueKey('floor-status-$s'),
                    label: tableStatusStyle(s).label,
                    icon: tableStatusStyle(s).icon,
                    selected: s == table.status,
                    onTap: s == table.status ? null : () => onStatus(s),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
