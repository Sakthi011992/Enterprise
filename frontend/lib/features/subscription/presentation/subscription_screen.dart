import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/entitlements/entitlements_provider.dart';
import '../../../core/ui/ui.dart';
import '../data/subscription_models.dart';
import '../data/subscription_providers.dart';
import '../data/subscription_repository.dart';
import 'subscription_features_section.dart';
import 'subscription_format.dart';
import 'subscription_invoices_section.dart';
import 'subscription_plan_cards.dart';
import 'subscription_request_dialog.dart';
import 'subscription_usage_section.dart';

/// `/settings/subscription`: plan cards, features with outlet switches, usage, invoices and
/// the data export. Needs `subscription.view`; changes need EDIT. Plan and add-on changes are
/// requests: the platform approves them and billing follows.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  String? _cycle;

  PlanOption? _nextPlan(SubscriptionView view) {
    final current = planOrder.indexOf(view.plan.key);
    final plans = [...view.plans]..sort((a, b) => a.order.compareTo(b.order));
    for (final p in plans) {
      if (planOrder.indexOf(p.key) > current) return p;
    }
    return null;
  }

  Future<void> _request(
    String kind, {
    PlanOption? plan,
    String? cycle,
    List<AddonRow> addons = const [],
  }) async {
    final l = context.subL10n;
    final sent = await showSubRequestDialog(
      context,
      kind: kind,
      planKey: plan?.key,
      planName: plan?.name,
      cycle: cycle,
      addons: addons,
    );
    if (sent && mounted) showAppToast(context, l.sub_request_sent);
  }

  Future<void> _toggle(String outletId, FeatureRow feature, bool enabled) async {
    final l = context.subL10n;
    try {
      await ref
          .read(subscriptionRepositoryProvider)
          .setOutletFeature(outletId: outletId, featureKey: feature.key, enabled: enabled);
      ref.invalidate(subscriptionViewProvider);
      // The nav and routes follow the toggle without a new sign-in.
      await ref.read(entitlementsProvider.notifier).refresh();
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  Future<void> _export() async {
    final l = context.subL10n;
    try {
      await ref.read(subscriptionRepositoryProvider).startExport();
      if (mounted) showAppToast(context, l.sub_export_started);
    } catch (e) {
      if (mounted) showAppToast(context, subErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.subL10n;
    final t = context.tokens;
    final session = ref.watch(sessionProvider).session;
    final canView = can(ref, Perm.subscriptionView, AccessLevel.view);
    final canEdit = can(ref, Perm.subscriptionView, AccessLevel.edit);
    final outletId = ref.watch(subscriptionOutletProvider) ?? session?.outlet.id ?? '';
    final view = ref.watch(subscriptionViewProvider(ref.watch(subscriptionOutletProvider)));

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.sub_no_access);
    } else {
      body = view.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList()),
        error: (e, _) => ErrorState(
          message: subErrorMessage(l, e),
          onRetry: () => ref.invalidate(subscriptionViewProvider),
        ),
        data: (v) {
          final next = _nextPlan(v);
          final cycle = _cycle ?? v.plan.cycle;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (v.pendingRequests > 0) ...[
                  InlineAlert(
                    key: const ValueKey('sub-pending-banner'),
                    tone: StatusTone.info,
                    message: l.sub_pending_requests(v.pendingRequests),
                  ),
                  SizedBox(height: t.spacing.md),
                ],
                SubscriptionPlanCards(
                  view: v,
                  cycle: cycle,
                  canEdit: canEdit,
                  onCycle: (c) => setState(() => _cycle = c),
                  onRequest: (plan, kind) => _request(kind, plan: plan, cycle: cycle),
                ),
                SizedBox(height: t.spacing.md),
                SubscriptionFeaturesSection(
                  features: v.features,
                  outlets: session?.outlets ?? const [],
                  outletId: outletId,
                  canEdit: canEdit,
                  onOutlet: (id) => ref.read(subscriptionOutletProvider.notifier).state = id,
                  onToggle: (f, enabled) => _toggle(outletId, f, enabled),
                  onUpgrade: (f) {
                    final target = _planByKey(v, ref.read(entitlementsProvider).features[f.key]?.upgradeTo) ?? next;
                    _request(PlanRequestKinds.upgrade, plan: target, cycle: cycle);
                  },
                ),
                SizedBox(height: t.spacing.md),
                SubscriptionUsageSection(
                  usage: v.usage,
                  canEdit: canEdit,
                  upgradeLabel: next == null ? null : l.sub_upgrade_to(next.name),
                  onBuyAddon: () => _request(PlanRequestKinds.addAddon, addons: v.addons),
                  onUpgrade: () => _request(PlanRequestKinds.upgrade, plan: next, cycle: cycle),
                ),
                SizedBox(height: t.spacing.md),
                const SubscriptionInvoicesSection(),
                SizedBox(height: t.spacing.lg),
              ],
            ),
          );
        },
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: l.sub_title,
                breadcrumb: l.sub_breadcrumb,
                actions: [
                  if (canView)
                    AppButton(
                      key: const ValueKey('sub-export'),
                      label: l.sub_export_data,
                      icon: Icons.download_outlined,
                      onPressed: _export,
                    ),
                ],
              ),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  PlanOption? _planByKey(SubscriptionView view, String? key) {
    if (key == null) return null;
    for (final p in view.plans) {
      if (p.key == key) return p;
    }
    return null;
  }
}
