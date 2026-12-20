import 'package:flutter/material.dart';

import '../../../core/auth/session.dart';
import '../../../core/theme/pos_tokens.dart';
import '../../../core/theme/screen_tokens.dart';
import '../../../core/ui/ui.dart';
import '../data/subscription_models.dart';
import 'subscription_format.dart';

/// The features table: what each feature needs, its status and the on / off switch for the
/// selected outlet. Features that aren't in the plan get an Upgrade button instead of a switch.
class SubscriptionFeaturesSection extends StatelessWidget {
  const SubscriptionFeaturesSection({
    super.key,
    required this.features,
    required this.outlets,
    required this.outletId,
    required this.onOutlet,
    required this.onToggle,
    required this.onUpgrade,
    required this.canEdit,
  });

  final List<FeatureRow> features;
  final List<OutletAccess> outlets;
  final String outletId;
  final ValueChanged<String> onOutlet;
  final void Function(FeatureRow feature, bool enabled) onToggle;
  final ValueChanged<FeatureRow> onUpgrade;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    return AppCard(
      key: const ValueKey('sub-features-section'),
      title: 'Your modules',
      actions: [
        if (outlets.length > 1)
          SizedBox(
            width: SubTokens.outletSelectWidth,
            child: AppSelect<String>(
              key: const ValueKey('sub-outlet-select'),
              label: l.sub_outlet_label,
              value: outlets.any((o) => o.id == outletId) ? outletId : null,
              items: [for (final o in outlets) AppSelectItem<String>(o.id, o.name)],
              onChanged: (v) {
                if (v != null) onOutlet(v);
              },
            ),
          ),
      ],
      child: LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / SubTokens.moduleCardMinWidth).floor().clamp(1, 3);
        final gap = t.spacing.md;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        // Modules you have first, then the ones you could add.
        final sorted = [...features.where((f) => f.inPlan), ...features.where((f) => !f.inPlan)];
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final f in sorted)
              SizedBox(
                width: width,
                child: _FeatureTile(feature: f, canEdit: canEdit, onToggle: onToggle, onUpgrade: onUpgrade),
              ),
          ],
        );
      }),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature, required this.canEdit, required this.onToggle, required this.onUpgrade});

  final FeatureRow feature;
  final bool canEdit;
  final void Function(FeatureRow feature, bool enabled) onToggle;
  final ValueChanged<FeatureRow> onUpgrade;

  StatusTone get _tone => switch (feature.status) {
        FeatureStatuses.included => StatusTone.success,
        FeatureStatuses.addonActive => StatusTone.info,
        FeatureStatuses.override => StatusTone.info,
        _ => StatusTone.neutral,
      };

  /// Icon for a module, by feature key; a puzzle piece for anything new.
  static IconData iconFor(String key) => switch (key) {
        'pos' || 'billing' => Icons.point_of_sale_outlined,
        'kds' || 'kitchen' => Icons.soup_kitchen_outlined,
        'inventory' || 'procurement' || 'supply' => Icons.inventory_2_outlined,
        'accounting' || 'tax' => Icons.account_balance_outlined,
        'online' || 'online_orders' => Icons.delivery_dining_outlined,
        'queue' => Icons.groups_outlined,
        'reservations' => Icons.event_seat_outlined,
        'crm' || 'loyalty' => Icons.loyalty_outlined,
        'hr' || 'payroll' => Icons.badge_outlined,
        'qr' || 'guest' || 'guest_ordering' => Icons.qr_code_2,
        'multi_outlet' || 'ho' => Icons.domain_outlined,
        'ai' => Icons.auto_awesome_outlined,
        'rooms' || 'hotel' => Icons.bed_outlined,
        _ => Icons.extension_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final ext = context.ext;
    final text = Theme.of(context).textTheme;
    final needs = feature.needs.isEmpty ? '' : l.sub_needs(feature.needs.join(', '));
    final String line;
    if (!feature.inPlan) {
      line = needs.isEmpty ? 'Add it to every outlet or only some.' : needs;
    } else {
      line = feature.outletEnabled ? 'On at this outlet' : 'Off at this outlet';
    }
    return Container(
      key: ValueKey('sub-feature-${feature.key}'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: SubTokens.moduleIcon,
              height: SubTokens.moduleIcon,
              decoration: BoxDecoration(color: ext.accentSubtle, shape: BoxShape.circle),
              child: Icon(iconFor(feature.key), size: t.typography.title.size, color: ext.onAccentSubtle),
            ),
            const Spacer(),
            StatusBadge(
              label: feature.inPlan ? subStatusLabel(l, feature.status) : 'Not added',
              tone: _tone,
            ),
          ]),
          SizedBox(height: t.spacing.sm),
          Text(feature.name, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.bodySmall?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.sm),
          if (feature.inPlan)
            Row(children: [
              Expanded(
                child: Text('On here', style: text.labelLarge),
              ),
              Semantics(
                label: feature.name,
                child: Switch(
                  key: ValueKey('sub-toggle-${feature.key}'),
                  value: feature.outletEnabled,
                  onChanged: canEdit ? (v) => onToggle(feature, v) : null,
                ),
              ),
            ])
          else
            AppButton(
              key: ValueKey('sub-upgrade-${feature.key}'),
              label: 'Add module',
              icon: Icons.add,
              variant: AppButtonVariant.primary,
              onPressed: canEdit ? () => onUpgrade(feature) : null,
            ),
        ],
      ),
    );
  }
}
