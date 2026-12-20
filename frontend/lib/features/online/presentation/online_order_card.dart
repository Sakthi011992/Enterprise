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

    final total = o.secondsLeftToAccept <= 0 ? 1 : o.secondsLeftToAccept;
    final ringColor = urgent ? t.color.content.danger : ext.onWarningSubtle;

    return Container(
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(
          color: o.needsAttention || urgent ? ext.dangerBorder : context.pos.cardBorder,
          width: o.needsAttention || urgent ? t.borderWidth.thick : t.borderWidth.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('onl-card-${o.id}'),
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.all(t.spacing.sm + 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    OnlineKindBadge(kind: o.kind),
                    const Spacer(),
                    if (isNew)
                      SizedBox(
                        width: GuestTokens.countdownRing,
                        height: GuestTokens.countdownRing,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: (left / total).clamp(0.0, 1.0),
                              strokeWidth: 3,
                              color: ringColor,
                              backgroundColor: context.pos.cardBorder,
                            ),
                            Text(
                              countdownLabel(left),
                              key: ValueKey('onl-countdown-${o.id}'),
                              style: TextStyle(
                                fontSize: t.typography.caption.size,
                                color: countdownColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(formatWire(o.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                SizedBox(height: t.spacing.xs),
                Text(
                  [
                    o.displayNumber,
                    if (o.isPickup) l.onl_fulfilment_pickup.toLowerCase(),
                  ].join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                    [
                      l.onl_items_count(o.itemsCount),
                      if (isNew) formatWire(o.total),
                      if (o.customerName != null && o.customerName!.isNotEmpty) o.customerName!,
                    ].join(' · '),
                    style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                  ),
                if (o.readyBy != null && !isNew && !OnlineStatus.isDone(o.status)) ...[
                  SizedBox(height: t.spacing.xs),
                  Row(children: [
                    Icon(Icons.schedule, size: 14, color: ext.onWarningSubtle),
                    SizedBox(width: t.spacing.xs),
                    Text('Ready by ${TimeOfDay.fromDateTime(o.readyBy!.toLocal()).format(context)}',
                        style: TextStyle(color: ext.onWarningSubtle, fontSize: t.typography.caption.size)),
                  ]),
                ],
                if (OnlineStatus.isDone(o.status) || o.needsAttention || (o.riderStatus?.isNotEmpty ?? false)) ...[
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
                      if (o.needsAttention)
                        KeyedSubtree(
                          key: ValueKey('onl-attention-${o.id}'),
                          child: StatusBadge(label: l.onl_needs_attention, tone: StatusTone.warning),
                        ),
                      if (o.riderStatus != null && o.riderStatus!.isNotEmpty)
                        StatusBadge(label: o.riderStatus!, tone: StatusTone.info),
                    ],
                  ),
                ],
                if (isNew && canAct) ...[
                  SizedBox(height: t.spacing.sm),
                  LayoutBuilder(builder: (context, box) {
                    final reject = AppButton(
                      key: ValueKey('onl-card-reject-${o.id}'),
                      label: l.onl_reject,
                      size: AppControlSize.sm,
                      onPressed: () => OnlineActions.reject(context, ref, o),
                    );
                    final accept = AppButton(
                      key: ValueKey('onl-card-accept-${o.id}'),
                      label: l.onl_accept,
                      icon: Icons.check,
                      variant: AppButtonVariant.primary,
                      size: AppControlSize.sm,
                      onPressed: o.needsAttention ? null : () => OnlineActions.accept(context, ref, o),
                    );
                    // Narrow board columns: Accept on top, full width, so neither label is cut.
                    if (box.maxWidth < OnlineTokens.cardButtonsRowMin) {
                      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        accept,
                        SizedBox(height: t.spacing.xs),
                        reject,
                      ]);
                    }
                    return Row(children: [
                      Expanded(flex: 2, child: reject),
                      SizedBox(width: t.spacing.sm),
                      Expanded(flex: 3, child: accept),
                    ]);
                  }),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
