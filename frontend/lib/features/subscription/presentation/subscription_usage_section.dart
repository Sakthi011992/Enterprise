import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/subscription_models.dart';
import 'subscription_format.dart';

/// Usage this month: one bar per meter, and a banner with Buy add-on / Upgrade when a limit is reached.
class SubscriptionUsageSection extends StatelessWidget {
  const SubscriptionUsageSection({
    super.key,
    required this.usage,
    required this.canEdit,
    required this.onBuyAddon,
    required this.onUpgrade,
    this.upgradeLabel,
  });

  final List<UsageRow> usage;
  final bool canEdit;
  final VoidCallback onBuyAddon;
  final VoidCallback onUpgrade;

  /// "Upgrade to Pro", or null when there is no higher plan.
  final String? upgradeLabel;

  String _value(BuildContext context, UsageRow u) {
    final l = context.subL10n;
    final unit = u.key == 'storage_gb' ? ' GB' : '';
    final used = u.used is int ? subCount(u.used) : u.used.toString();
    if (u.limit == null) return '$used$unit · ${l.sub_unlimited}';
    return '$used / ${u.limit is int ? subCount(u.limit!) : u.limit}$unit';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final ext = context.ext;
    UsageRow? reached;
    for (final u in usage) {
      if (u.reached) {
        reached = u;
        break;
      }
    }
    return AppCard(
      key: const ValueKey('sub-usage-section'),
      title: l.sub_usage_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final u in usage) ...[
            Row(
              children: [
                Expanded(child: Text(subLimitLabel(l, u.key))),
                Text(_value(context, u), key: ValueKey('sub-usage-text-${u.key}')),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(t.radius.pill),
              child: LinearProgressIndicator(
                key: ValueKey('sub-usage-${u.key}'),
                value: u.fraction,
                minHeight: 8,
                backgroundColor: ext.neutralSubtle,
                color: u.reached ? ext.statusAmber : ext.statusGreen,
              ),
            ),
            SizedBox(height: t.spacing.md),
          ],
          if (reached != null) ...[
            InlineAlert(
              key: const ValueKey('sub-limit-banner'),
              tone: StatusTone.warning,
              message: l.sub_limit_reached(subLimitLabel(l, reached.key)),
            ),
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.xs,
              children: [
                AppButton(
                  key: const ValueKey('sub-buy-addon'),
                  label: l.sub_buy_addon,
                  onPressed: canEdit ? onBuyAddon : null,
                ),
                if (upgradeLabel != null)
                  AppButton(
                    key: const ValueKey('sub-upgrade-plan'),
                    label: upgradeLabel!,
                    variant: AppButtonVariant.primary,
                    onPressed: canEdit ? onUpgrade : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
