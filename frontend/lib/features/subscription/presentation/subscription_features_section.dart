import 'package:flutter/material.dart';

import '../../../core/auth/session.dart';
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
      title: l.sub_features_title,
      actions: [
        if (outlets.length > 1)
          SizedBox(
            width: 220,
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
      child: Column(
        children: [
          for (final f in features) ...[
            _FeatureTile(feature: f, canEdit: canEdit, onToggle: onToggle, onUpgrade: onUpgrade),
            SizedBox(height: t.spacing.sm),
          ],
        ],
      ),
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

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final needs = feature.needs.isEmpty ? '' : ' · ${l.sub_needs(feature.needs.join(', '))}';
    return Container(
      key: ValueKey('sub-feature-${feature.key}'),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.subtle, width: t.borderWidth.hairline),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: t.spacing.md,
        runSpacing: t.spacing.xs,
        children: [
          SizedBox(
            width: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(feature.name, style: text.titleSmall),
                Text('${feature.includedIn}$needs', style: text.bodySmall),
              ],
            ),
          ),
          StatusBadge(label: subStatusLabel(l, feature.status), tone: _tone),
          if (feature.inPlan)
            Semantics(
              label: feature.name,
              child: Switch(
                key: ValueKey('sub-toggle-${feature.key}'),
                value: feature.outletEnabled,
                onChanged: canEdit ? (v) => onToggle(feature, v) : null,
              ),
            )
          else
            AppButton(
              key: ValueKey('sub-upgrade-${feature.key}'),
              label: l.sub_upgrade,
              onPressed: canEdit ? () => onUpgrade(feature) : null,
            ),
        ],
      ),
    );
  }
}
