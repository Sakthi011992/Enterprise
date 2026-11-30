import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/crm_providers.dart';
import 'crm_l10n.dart';

/// Today's unconfirmed bookings, shown on the "Customers & bookings" nav
/// entry. Hidden at zero.
class CrmNavBadge extends ConsumerWidget {
  const CrmNavBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(crmLiveProvider);
    final count = ref.watch(unconfirmedBookingsCountProvider);
    if (count <= 0) return const SizedBox.shrink();
    final t = context.tokens;
    final ext = context.ext;
    return Semantics(
      label: context.crmL10n.crm_nav_badge_label(count),
      child: Container(
        key: const ValueKey('crm-nav-badge'),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.sm - 2, vertical: 1),
        decoration: BoxDecoration(
          color: ext.neutralSubtle,
          borderRadius: BorderRadius.circular(t.radius.pill),
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ext.onNeutralSubtle),
        ),
      ),
    );
  }
}
