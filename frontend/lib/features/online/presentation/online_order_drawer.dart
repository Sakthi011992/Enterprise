import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../../../l10n/app_localizations.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_actions.dart';
import 'online_l10n.dart';
import 'online_order_card.dart';

String _actionLabel(OnlineAction a, AppLocalizations l, OnlineOrderSummary o) => switch (a) {
      OnlineAction.accept => l.onl_accept,
      OnlineAction.reject => l.onl_reject,
      OnlineAction.ready => l.onl_mark_ready,
      OnlineAction.dispatch => dispatchNeedsRider(o) ? l.onl_dispatch : l.onl_handed_over,
      OnlineAction.complete => l.onl_complete,
      OnlineAction.cancel => l.onl_cancel_order,
    };

/// The detail of one online order: lines (unmatched in red with Map item), customer, address,
/// instructions, OTP, rider, timeline and the actions that fit its status.
class OnlineOrderDrawer extends ConsumerWidget {
  const OnlineOrderDrawer({super.key, required this.orderId, required this.mockKinds});

  final String orderId;

  /// Channel kinds on the Mock provider: the simulator buttons show for these.
  final Set<String> mockKinds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final detail = ref.watch(onlineOrderDetailProvider(orderId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: detail.when(
            skipLoadingOnReload: true,
            loading: () => const DelayedSkeleton(child: SkeletonList()),
            error: (e, _) => ErrorState(
              message: onlErrorMessage(l, e),
              onRetry: () => ref.invalidate(onlineOrderDetailProvider(orderId)),
            ),
            data: (d) => _Body(detail: d, mockKinds: mockKinds),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(t.spacing.sm),
          child: Align(
            alignment: Alignment.centerRight,
            child: AppButton(
              key: const ValueKey('onl-drawer-close'),
              label: l.onl_close,
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.detail, required this.mockKinds});

  final OnlineOrderDetail detail;
  final Set<String> mockKinds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final o = detail.summary;
    final canAct = can(ref, Perm.onlineOrders, AccessLevel.edit);
    final canManage = can(ref, Perm.onlineManage, AccessLevel.edit);
    final actions = canAct ? actionsFor(o) : const <OnlineAction>[];
    final simulate = canManage && mockKinds.contains(o.kind) && ChannelKinds.isAggregator(o.kind) && !OnlineStatus.isDone(o.status);

    Widget section(String title, List<Widget> children) => Padding(
          padding: EdgeInsets.only(top: t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              SizedBox(height: t.spacing.xs),
              ...children,
            ],
          ),
        );
    Widget kv(String key, String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120, child: Text(label, style: TextStyle(color: t.color.content.secondary))),
              Expanded(child: Text(value, key: ValueKey(key))),
            ],
          ),
        );

    return ListView(
      key: ValueKey('onl-drawer-${o.id}'),
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        Row(
          children: [
            OnlineKindBadge(kind: o.kind),
            SizedBox(width: t.spacing.sm),
            Expanded(child: Text(o.displayNumber, style: Theme.of(context).textTheme.titleLarge)),
            StatusBadge(
              key: const ValueKey('onl-drawer-status'),
              label: onlStatusLabel(l, o.status),
              tone: switch (o.status) {
                OnlineStatus.completed => StatusTone.success,
                OnlineStatus.cancelled => StatusTone.danger,
                OnlineStatus.placed => StatusTone.warning,
                _ => StatusTone.info,
              },
            ),
          ],
        ),
        if (detail.unmatchedCount > 0) ...[
          SizedBox(height: t.spacing.sm),
          InlineAlert(
            key: const ValueKey('onl-drawer-attention'),
            tone: StatusTone.warning,
            message: l.onl_attention_banner(detail.unmatchedCount),
          ),
        ],
        section(l.onl_drawer_items, [
          for (var i = 0; i < detail.lines.length; i++) _LineRow(index: i, line: detail.lines[i], order: o, canAct: canAct),
        ]),
        section(l.onl_drawer_totals, [
          kv('onl-drawer-subtotal', l.onl_subtotal, formatWire(detail.subtotal, alwaysPaise: true)),
          if (paiseOrZero(detail.packaging) != 0) kv('onl-drawer-packaging', l.onl_packaging, formatWire(detail.packaging, alwaysPaise: true)),
          if (paiseOrZero(detail.deliveryFee) != 0) kv('onl-drawer-delivery-fee', l.onl_delivery_fee, formatWire(detail.deliveryFee, alwaysPaise: true)),
          if (paiseOrZero(detail.discount) != 0) kv('onl-drawer-discount', l.onl_discount, '-${formatWire(detail.discount, alwaysPaise: true)}'),
          if (!detail.ecoTax) kv('onl-drawer-tax', l.onl_tax, formatWire(detail.tax, alwaysPaise: true)),
          kv('onl-drawer-total', l.onl_total, formatWire(o.total, alwaysPaise: true)),
          if (detail.ecoTax)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(
                l.onl_eco_tax_note,
                key: const ValueKey('onl-drawer-eco-note'),
                style: TextStyle(color: t.color.content.secondary),
              ),
            ),
        ]),
        section(l.onl_drawer_customer, [
          if (o.customerName != null && o.customerName!.isNotEmpty) kv('onl-drawer-customer', l.onl_customer, o.customerName!),
          if (detail.customerPhone != null) kv('onl-drawer-phone', l.onl_phone, detail.customerPhone!),
          if (detail.address != null) kv('onl-drawer-address', l.onl_address, detail.address!),
          kv('onl-drawer-payment', l.onl_payment, onlPaymentLabel(l, o.paymentMode)),
          if (detail.instructions != null && detail.instructions!.isNotEmpty)
            kv('onl-drawer-instructions', l.onl_instructions, detail.instructions!),
          if (detail.otp != null && detail.otp!.isNotEmpty) kv('onl-drawer-otp', l.onl_otp, detail.otp!),
          if (detail.riderName != null || o.riderStatus != null)
            kv(
              'onl-drawer-rider',
              l.onl_rider,
              [
                if (detail.riderName != null) detail.riderName!,
                if (detail.riderPhone != null) detail.riderPhone!,
                if (o.riderStatus != null) o.riderStatus!,
              ].join(' · '),
            ),
        ]),
        if (detail.events.isNotEmpty)
          section(l.onl_drawer_timeline, [
            for (final e in detail.events)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  [
                    if (e.createdAt != null) onlClock(e.createdAt!),
                    e.toStatus != null ? onlStatusLabel(l, e.toStatus!) : e.kind,
                    if (e.message != null && e.message!.isNotEmpty) e.message!,
                  ].join(' · '),
                  style: TextStyle(color: t.color.content.secondary),
                ),
              ),
          ]),
        if (simulate)
          section(l.onl_drawer_simulator, [
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                AppButton(
                  key: const ValueKey('onl-sim-rider'),
                  label: l.onl_sim_rider,
                  size: AppControlSize.sm,
                  onPressed: () => _simulate(context, ref, o, 'Dispatched', riderStatus: 'picked_up', riderName: l.onl_sim_rider_name),
                ),
                AppButton(
                  key: const ValueKey('onl-sim-completed'),
                  label: l.onl_sim_completed,
                  size: AppControlSize.sm,
                  onPressed: () => _simulate(context, ref, o, 'Completed'),
                ),
                AppButton(
                  key: const ValueKey('onl-sim-customer-cancel'),
                  label: l.onl_sim_customer_cancel,
                  size: AppControlSize.sm,
                  onPressed: () => _simulate(context, ref, o, 'customer_cancelled'),
                ),
              ],
            ),
          ]),
        if (actions.isNotEmpty) ...[
          SizedBox(height: t.spacing.lg),
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              for (final a in actions)
                AppButton(
                  key: ValueKey('onl-action-${a.name}'),
                  label: _actionLabel(a, l, o),
                  variant: switch (a) {
                    OnlineAction.accept || OnlineAction.ready || OnlineAction.dispatch || OnlineAction.complete => AppButtonVariant.primary,
                    _ => AppButtonVariant.danger,
                  },
                  onPressed: a == OnlineAction.accept && o.needsAttention ? null : () => OnlineActions.perform(context, ref, o, a),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _simulate(BuildContext context, WidgetRef ref, OnlineOrderSummary o, String status,
      {String? riderStatus, String? riderName}) async {
    final l = context.onlL10n;
    try {
      await ref.read(onlineRepositoryProvider).simulateStatus(o.id, status: status, riderStatus: riderStatus, riderName: riderName);
      refreshOnline(ref);
    } catch (e) {
      if (context.mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }
}

class _LineRow extends ConsumerWidget {
  const _LineRow({required this.index, required this.line, required this.order, required this.canAct});

  final int index;
  final OnlineLine line;
  final OnlineOrderSummary order;
  final bool canAct;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final ext = context.ext;
    final bad = line.unmatched;
    final mods = [for (final m in line.modifiers) m.name];
    return Container(
      key: ValueKey('onl-line-$index'),
      margin: EdgeInsets.only(bottom: t.spacing.xs),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        color: bad ? ext.dangerSubtle : null,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: bad ? ext.dangerBorder : t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${line.qty} × ${line.name}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: bad ? ext.onDangerSubtle : t.color.content.primary),
                ),
              ),
              Text(formatWire(line.total, alwaysPaise: true)),
            ],
          ),
          if (mods.isNotEmpty) Text(mods.join(' · '), style: TextStyle(color: t.color.content.secondary)),
          if (line.note != null && line.note!.isNotEmpty) Text(line.note!, style: TextStyle(color: t.color.content.secondary)),
          if (bad) ...[
            SizedBox(height: t.spacing.xs),
            Text(
              onlUnmatchedLabel(l, line.unmatchedReason!),
              key: ValueKey('onl-line-reason-$index'),
              style: TextStyle(color: ext.onDangerSubtle),
            ),
            if (canAct && order.status == OnlineStatus.placed)
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  key: ValueKey('onl-map-$index'),
                  label: l.onl_map_item,
                  size: AppControlSize.sm,
                  onPressed: () => OnlineActions.mapLine(context, ref, order, index, line),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
