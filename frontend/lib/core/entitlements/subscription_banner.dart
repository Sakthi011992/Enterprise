import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../auth/session_controller.dart';
import '../shell/nav_registry.dart';
import '../ui/ui.dart';
import 'entitlements_models.dart';
import 'entitlements_provider.dart';
import 'feature_nav.dart';
import 'sub_l10n.dart';

/// Strip at the top of the shell for past due, grace, read-only and suspended.
/// Hidden when the subscription is in good standing.
class SubscriptionBanner extends ConsumerWidget {
  const SubscriptionBanner({super.key});

  static String kindFor(Entitlements e) {
    final banner = e.banner;
    if (banner != null && banner.kind.isNotEmpty) return banner.kind;
    switch (e.mode) {
      case AppMode.readOnly:
        return 'READ_ONLY';
      case AppMode.suspended:
        return 'SUSPENDED';
      case AppMode.banner:
        return 'PAST_DUE';
      case AppMode.normal:
        return '';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(entitlementsProvider);
    final banner = e.banner;
    final show = banner != null || e.mode == AppMode.readOnly || e.mode == AppMode.suspended;
    if (!show) return const SizedBox.shrink();
    final l = context.subL10n;
    final kind = kindFor(e);
    final tone = switch (kind) {
      'READ_ONLY' || 'SUSPENDED' => StatusTone.danger,
      'PAST_DUE' || 'GRACE' => StatusTone.warning,
      _ => StatusTone.info,
    };
    var text = banner?.text ?? '';
    if (text.isEmpty) {
      text = switch (kind) {
        'PAST_DUE' => l.sub_banner_past_due,
        'GRACE' => l.sub_banner_grace,
        'READ_ONLY' => l.sub_banner_read_only,
        'SUSPENDED' => l.sub_banner_suspended,
        _ => l.sub_banner_generic,
      };
      final due = banner?.dueAt;
      if (due != null && (kind == 'PAST_DUE' || kind == 'GRACE')) {
        text = '$text ${l.sub_banner_due(DateFormat('d MMM y').format(due.toLocal()))}';
      }
    }
    final admin = isSubscriptionAdmin(ref.watch(sessionProvider).session);
    return KeyedSubtree(
      key: ValueKey('sub-banner-${kind.toLowerCase()}'),
      child: AppBanner(
        message: text,
        tone: tone,
        actionLabel: admin ? l.sub_banner_action : null,
        onAction: admin ? () => context.go(subscriptionRoute) : null,
      ),
    );
  }
}

/// "Upgrade" chip on a locked nav entry.
class NavUpgradeChip extends StatelessWidget {
  const NavUpgradeChip({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    return Container(
      key: ValueKey('nav-upgrade-$itemId'),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: ext.accentSubtle,
        borderRadius: BorderRadius.circular(t.radius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, size: 12, color: ext.onAccentSubtle),
          const SizedBox(width: 4),
          Text(
            context.subL10n.sub_upgrade,
            style: TextStyle(color: ext.onAccentSubtle, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// The nav the shell shows: the session's items after entitlements.
final entitledNavProvider = Provider<NavEntitlementView>((ref) {
  final session = ref.watch(sessionProvider).session;
  final entitlements = ref.watch(entitlementsProvider);
  return applyNavEntitlements(
    items: visibleNavItems(session),
    session: session,
    entitlements: entitlements,
  );
});
