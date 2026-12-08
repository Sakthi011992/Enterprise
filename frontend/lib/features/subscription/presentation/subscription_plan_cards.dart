import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/subscription_models.dart';
import 'subscription_format.dart';

/// The plan cards with the monthly / yearly switch. Each card's action opens a request.
class SubscriptionPlanCards extends StatelessWidget {
  const SubscriptionPlanCards({
    super.key,
    required this.view,
    required this.cycle,
    required this.onCycle,
    required this.onRequest,
    required this.canEdit,
  });

  final SubscriptionView view;
  final String cycle;
  final ValueChanged<String> onCycle;

  /// Called with the plan the person picked and the request kind (`UPGRADE` or `DOWNGRADE`).
  final void Function(PlanOption plan, String kind) onRequest;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final plan = view.plan;
    final current = planOrder.indexOf(plan.key);
    final plans = [...view.plans]..sort((a, b) => a.order.compareTo(b.order));
    final renews = subDate(plan.renewsOn);
    return AppCard(
      key: const ValueKey('sub-plan-section'),
      title: l.sub_plan_title,
      actions: [
        AppButton(
          key: const ValueKey('sub-cycle-monthly'),
          label: l.sub_cycle_monthly,
          variant: cycle == BillingCycles.monthly ? AppButtonVariant.primary : AppButtonVariant.secondary,
          onPressed: () => onCycle(BillingCycles.monthly),
        ),
        SizedBox(width: t.spacing.xs),
        AppButton(
          key: const ValueKey('sub-cycle-yearly'),
          label: l.sub_cycle_yearly,
          variant: cycle == BillingCycles.yearly ? AppButtonVariant.primary : AppButtonVariant.secondary,
          onPressed: () => onCycle(BillingCycles.yearly),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              plan.yearly ? l.sub_billed_yearly : l.sub_billed_monthly,
              if (renews.isNotEmpty) l.sub_renews_on(renews),
            ].join(' · '),
            key: const ValueKey('sub-plan-summary'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          SizedBox(height: t.spacing.md),
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [
              for (final p in plans)
                SizedBox(
                  width: 250,
                  child: _PlanCard(
                    plan: p,
                    isCurrent: p.key == plan.key,
                    cycle: cycle,
                    actionKind: planOrder.indexOf(p.key) > current ? PlanRequestKinds.upgrade : PlanRequestKinds.downgrade,
                    canEdit: canEdit,
                    onRequest: onRequest,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.isCurrent,
    required this.cycle,
    required this.actionKind,
    required this.canEdit,
    required this.onRequest,
  });

  final PlanOption plan;
  final bool isCurrent;
  final String cycle;
  final String actionKind;
  final bool canEdit;
  final void Function(PlanOption plan, String kind) onRequest;

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final price = plan.priceFor(cycle);
    final custom = price == null;
    final enterprise = plan.key == 'enterprise';
    final limits = [
      for (final key in const ['outlets', 'users', 'screens'])
        if (plan.limits.containsKey(key)) '${subLimitLabel(l, key)}: ${plan.limits[key] ?? l.sub_unlimited}',
    ];
    final label = enterprise
        ? l.sub_plan_talk_to_sales
        : (actionKind == PlanRequestKinds.upgrade ? l.sub_upgrade : l.sub_plan_downgrade);
    return Container(
      key: ValueKey('sub-plan-${plan.key}'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(
          color: isCurrent ? t.color.border.accent : t.color.border.standard,
          width: isCurrent ? t.borderWidth.thick : t.borderWidth.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(plan.name, style: Theme.of(context).textTheme.titleMedium)),
              if (isCurrent)
                StatusBadge(key: ValueKey('sub-plan-current-${plan.key}'), label: l.sub_plan_current, tone: StatusTone.success),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            custom ? l.sub_plan_custom_price : l.sub_plan_price(subMoney(price), cycle == BillingCycles.yearly ? l.sub_per_year : l.sub_per_month),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          SizedBox(height: t.spacing.sm),
          for (final line in limits) Text(line, style: Theme.of(context).textTheme.bodySmall),
          SizedBox(height: t.spacing.md),
          if (!isCurrent)
            AppButton(
              key: ValueKey('sub-plan-action-${plan.key}'),
              label: label,
              variant: actionKind == PlanRequestKinds.upgrade ? AppButtonVariant.primary : AppButtonVariant.secondary,
              onPressed: canEdit ? () => onRequest(plan, actionKind) : null,
            ),
        ],
      ),
    );
  }
}
