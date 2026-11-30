import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/crm_models.dart';
import 'crm_l10n.dart';

/// Tier name as a badge. The name comes from the config, not the ARB files.
class CrmTierBadge extends StatelessWidget {
  const CrmTierBadge({super.key, required this.tier});

  final CrmTierRef tier;

  @override
  Widget build(BuildContext context) =>
      StatusBadge(label: tier.name.isEmpty ? tier.key : tier.name, tone: crmTierTone(tier.key));
}

/// One number with a caption, as on the customer page header.
class CrmStatTile extends StatelessWidget {
  const CrmStatTile({super.key, required this.label, required this.value, this.valueKey});

  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall?.copyWith(color: t.color.content.secondary)),
          SizedBox(height: t.spacing.xs),
          Text(
            value,
            key: valueKey,
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// A labelled checkbox row (consent toggles, switches in forms).
class CrmCheckRow extends StatelessWidget {
  const CrmCheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Checkbox(value: value, onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label),
                  if (hint != null)
                    Text(hint!, style: TextStyle(color: t.color.content.secondary, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
