import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';
import 'settlement_dialog.dart';

/// `/online/settlements`: the platforms' payouts. Enter a payout statement against the orders the
/// platform owes for the period, see the difference, post it to the books, or void it.
/// Needs `online.settlements`.
class SettlementsScreen extends ConsumerStatefulWidget {
  const SettlementsScreen({super.key});

  @override
  ConsumerState<SettlementsScreen> createState() => _SettlementsScreenState();
}

class _SettlementsScreenState extends ConsumerState<SettlementsScreen> {
  String _channelFilter = '';

  Future<void> _new(List<OnlineChannel> channels, {OnlineSettlement? editing}) async {
    final l = context.onlL10n;
    final aggregators = [for (final c in channels) if (ChannelKinds.isAggregator(c.kind)) c];
    if (aggregators.isEmpty) {
      showAppToast(context, l.onl_st_no_channels);
      return;
    }
    final saved = await showSettlementDialog(context, channels: aggregators, editing: editing);
    if (saved == null) return;
    ref.invalidate(onlineSettlementsProvider);
    if (mounted) showAppToast(context, l.onl_st_saved(saved.number));
  }

  Future<void> _post(OnlineSettlement s) async {
    final l = context.onlL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.onl_st_post_title(s.number),
      message: paiseOrZero(s.difference) == 0 ? l.onl_st_post_message : l.onl_st_post_message_diff(s.difference),
      confirmLabel: l.onl_st_post,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(onlineRepositoryProvider).postSettlement(s.id);
      ref.invalidate(onlineSettlementsProvider);
      if (mounted) showAppToast(context, l.onl_st_posted(s.number));
    } catch (e) {
      if (mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  Future<void> _void(OnlineSettlement s) async {
    final l = context.onlL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.onl_st_void_title(s.number),
      message: s.status == SettlementStatuses.posted ? l.onl_st_void_message_posted : l.onl_st_void_message,
      confirmLabel: l.onl_st_void,
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(onlineRepositoryProvider).voidSettlement(s.id);
      ref.invalidate(onlineSettlementsProvider);
      if (mounted) showAppToast(context, l.onl_st_voided(s.number));
    } catch (e) {
      if (mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final canView = can(ref, Perm.onlineSettlements, AccessLevel.view);
    final canEdit = can(ref, Perm.onlineSettlements, AccessLevel.edit);
    final channels = ref.watch(onlineChannelsProvider).valueOrNull ?? const <OnlineChannel>[];
    final settlements = ref.watch(onlineSettlementsProvider);
    String kindOf(String channelId) {
      for (final c in channels) {
        if (c.id == channelId) return onlKindLabel(l, c.kind);
      }
      return '';
    }

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.onl_no_access);
    } else {
      body = settlements.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList()),
        error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(onlineSettlementsProvider)),
        data: (all) {
          final list = [for (final s in all) if (_channelFilter.isEmpty || s.channelId == _channelFilter) s];
          if (list.isEmpty) {
            return EmptyState(
              key: const ValueKey('onl-st-empty'),
              title: l.onl_st_empty,
              message: l.onl_st_empty_hint,
              icon: Icons.account_balance_wallet_outlined,
              actionLabel: canEdit ? l.onl_st_new : null,
              onAction: canEdit ? () => _new(channels) : null,
            );
          }
          return ListView(
            key: const ValueKey('onl-st-list'),
            children: [for (final s in list) _row(l, t, s, kindOf(s.channelId), channels, canEdit)],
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
                title: l.onl_st_title,
                breadcrumb: l.onl_breadcrumb_accounting,
                actions: [
                  if (canView && channels.length > 1)
                    SizedBox(
                      width: 200,
                      child: AppSelect<String>(
                        key: const ValueKey('onl-st-filter'),
                        label: l.onl_st_channel,
                        value: _channelFilter,
                        items: [
                          AppSelectItem('', l.onl_st_all_channels),
                          for (final c in channels)
                            if (ChannelKinds.isAggregator(c.kind)) AppSelectItem(c.id, onlKindLabel(l, c.kind)),
                        ],
                        onChanged: (v) => setState(() => _channelFilter = v ?? ''),
                      ),
                    ),
                  if (canEdit)
                    AppButton(
                      key: const ValueKey('onl-st-new'),
                      label: l.onl_st_new,
                      icon: Icons.add,
                      variant: AppButtonVariant.primary,
                      onPressed: () => _new(channels),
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

  Widget _row(AppLocalizations l, ThemeTokens t, OnlineSettlement s, String kind, List<OnlineChannel> channels, bool canEdit) {
    final diff = paiseOrZero(s.difference);
    final voided = s.status == SettlementStatuses.voided;
    return Container(
      key: ValueKey('onl-st-row-${s.id}'),
      margin: EdgeInsets.only(bottom: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${s.number} · $kind', style: Theme.of(context).textTheme.titleSmall),
              KeyedSubtree(
                key: ValueKey('onl-st-status-${s.id}'),
                child: StatusBadge(label: onlSettlementStatusLabel(l, s.status), tone: onlSettlementTone(s.status)),
              ),
              Text(
                '${onlShortDate(s.periodFrom)} – ${onlShortDate(s.periodTo)}',
                style: TextStyle(color: t.color.content.secondary),
              ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Wrap(
            spacing: t.spacing.lg,
            runSpacing: t.spacing.xs,
            children: [
              Text(l.onl_st_row_orders(s.ordersCount, formatWire(s.expected, alwaysPaise: true))),
              Text(l.onl_st_row_commission(formatWire(s.commission, alwaysPaise: true))),
              Text(l.onl_st_row_payout(formatWire(s.payout, alwaysPaise: true))),
              Text(
                l.onl_st_row_difference(paiseText(diff)),
                key: ValueKey('onl-st-diff-${s.id}'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: voided ? t.color.content.muted : (diff == 0 ? context.ext.statusGreen : t.color.content.danger),
                ),
              ),
            ],
          ),
          if (canEdit && !voided) ...[
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                if (s.status == SettlementStatuses.draft)
                  AppButton(
                    key: ValueKey('onl-st-edit-${s.id}'),
                    label: l.onl_st_edit,
                    size: AppControlSize.sm,
                    onPressed: () => _new(channels, editing: s),
                  ),
                if (s.status == SettlementStatuses.draft)
                  AppButton(
                    key: ValueKey('onl-st-post-${s.id}'),
                    label: l.onl_st_post,
                    variant: AppButtonVariant.primary,
                    size: AppControlSize.sm,
                    onPressed: () => _post(s),
                  ),
                AppButton(
                  key: ValueKey('onl-st-void-${s.id}'),
                  label: l.onl_st_void,
                  variant: AppButtonVariant.danger,
                  size: AppControlSize.sm,
                  onPressed: () => _void(s),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
