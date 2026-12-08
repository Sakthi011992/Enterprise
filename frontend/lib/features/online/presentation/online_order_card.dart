import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/online_models.dart';
import '../domain/online_rules.dart';
import 'online_actions.dart';
import 'online_l10n.dart';

/// Channel pill: Swiggy, Zomato or Own ordering.
class OnlineKindBadge extends StatelessWidget {
  const OnlineKindBadge({super.key, required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) =>
      StatusBadge(label: onlKindLabel(context.onlL10n, kind), tone: onlKindTone(kind));
}

/// One order on the board. Keys: `onl-card-<id>`, `onl-countdown-<id>`, `onl-attention-<id>`,
/// `onl-card-accept-<id>`, `onl-card-reject-<id>`.
class OnlineOrderCard extends ConsumerWidget {
  const OnlineOrderCard({super.key, required this.order, required this.now, required this.canAct, required this.onOpen});

  final OnlineOrderSummary order;

  /// "Now" for the countdown.
  final DateTime now;
  final bool canAct;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final ext = context.ext;
    final o = order;
    final isNew = o.status == OnlineStatus.placed;
    final left = o.secondsLeftAt(now);
    final urgent = isNew && left < countdownDangerSeconds;
    final countdownColor = urgent ? t.color.content.danger : t.color.content.primary;

    return Container(
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(
          color: o.needsAttention ? ext.dangerBorder : t.color.border.subtle,
          width: t.borderWidth.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('onl-card-${o.id}'),
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.all(t.spacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    OnlineKindBadge(kind: o.kind),
                    SizedBox(width: t.spacing.sm),
                    Expanded(
                      child: Text(
                        o.displayNumber,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (isNew)
                      Text(
                        countdownLabel(left),
                        key: ValueKey('onl-countdown-${o.id}'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: countdownColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(
                  [
                    l.onl_items_count(o.itemsCount),
                    formatWire(o.total),
                    if (o.customerName != null && o.customerName!.isNotEmpty) o.customerName!,
                  ].join(' · '),
                  style: TextStyle(color: t.color.content.secondary),
                ),
                SizedBox(height: t.spacing.xs),
                Wrap(
                  spacing: t.spacing.xs,
                  runSpacing: t.spacing.xs,
                  children: [
                    if (OnlineStatus.isDone(o.status))
                      StatusBadge(
                        label: onlStatusLabel(l, o.status),
                        tone: o.status == OnlineStatus.completed ? StatusTone.success : StatusTone.danger,
                      ),
                    StatusBadge(
                      label: o.isPickup ? l.onl_fulfilment_pickup : l.onl_fulfilment_delivery,
                      tone: StatusTone.neutral,
                    ),
                    if (o.needsAttention)
                      KeyedSubtree(
                        key: ValueKey('onl-attention-${o.id}'),
                        child: StatusBadge(label: l.onl_needs_attention, tone: StatusTone.warning),
                      ),
                    if (o.riderStatus != null && o.riderStatus!.isNotEmpty)
                      StatusBadge(label: o.riderStatus!, tone: StatusTone.info),
                  ],
                ),
                if (isNew && canAct) ...[
                  SizedBox(height: t.spacing.sm),
                  Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.sm,
                    children: [
                      AppButton(
                        key: ValueKey('onl-card-accept-${o.id}'),
                        label: l.onl_accept,
                        variant: AppButtonVariant.primary,
                        size: AppControlSize.sm,
                        onPressed: o.needsAttention ? null : () => OnlineActions.accept(context, ref, o),
                      ),
                      AppButton(
                        key: ValueKey('onl-card-reject-${o.id}'),
                        label: l.onl_reject,
                        variant: AppButtonVariant.danger,
                        size: AppControlSize.sm,
                        onPressed: () => OnlineActions.reject(context, ref, o),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
