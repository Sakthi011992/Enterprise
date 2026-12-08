import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/session_controller.dart';
import '../ui/ui.dart';
import 'entitlements_models.dart';
import 'feature_nav.dart';
import 'sub_l10n.dart';

/// Shown instead of a page whose feature is not in the plan, is switched off at
/// this outlet, or while the subscription is suspended. Admins get an
/// "Upgrade" button that opens Subscription; everyone else is told to ask an admin.
class LockedFeatureScreen extends ConsumerWidget {
  const LockedFeatureScreen({super.key, this.feature, this.reason});

  /// Feature key from the route (`?feature=accounting`), or null.
  final String? feature;

  /// `NOT_IN_PLAN`, `OFF_AT_OUTLET` or `SUSPENDED`.
  final String? reason;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.subL10n;
    final admin = isSubscriptionAdmin(ref.watch(sessionProvider).session);
    final suspended = reason == 'SUSPENDED';
    final offAtOutlet = reason == FeatureReasons.offAtOutlet;
    final title = suspended
        ? l.sub_locked_suspended_title
        : (offAtOutlet ? l.sub_locked_outlet_title : l.sub_locked_title);
    final message = suspended
        ? l.sub_locked_suspended_body
        : (offAtOutlet ? l.sub_locked_outlet_body : (admin ? l.sub_locked_admin_body : l.sub_locked_staff_body));
    return Center(
      key: const ValueKey('sub-locked-screen'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: EmptyState(
          title: title,
          message: message,
          icon: Icons.lock_outline,
          actionLabel: admin ? (suspended ? l.sub_locked_open_subscription : l.sub_upgrade) : null,
          onAction: admin ? () => context.go(subscriptionRoute) : null,
        ),
      ),
    );
  }
}
