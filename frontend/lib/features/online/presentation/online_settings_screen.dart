import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/auth/session_controller.dart';
import '../../../core/ui/ui.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import 'online_channel_card.dart';
import 'online_credentials_card.dart';
import 'online_l10n.dart';

/// `/settings/online`: the three channels (Swiggy, Zomato, own ordering) and the UrbanPiper
/// credentials for the current outlet. Needs `online.manage`.
class OnlineSettingsScreen extends ConsumerWidget {
  const OnlineSettingsScreen({super.key});

  Future<void> _setUp(BuildContext context, WidgetRef ref, String kind) async {
    final l = context.onlL10n;
    try {
      await ref.read(onlineRepositoryProvider).createChannel(
            kind: kind,
            provider: kind == ChannelKinds.own ? ChannelProviders.none : ChannelProviders.mock,
          );
      ref.invalidate(onlineChannelsProvider);
    } catch (e) {
      if (context.mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final canView = can(ref, Perm.onlineManage, AccessLevel.view);
    final canEdit = can(ref, Perm.onlineManage, AccessLevel.edit);
    final channels = ref.watch(onlineChannelsProvider);
    final code = ref.watch(sessionProvider).session?.outlet.code ?? '';

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.onl_no_access);
    } else {
      body = channels.when(
        skipLoadingOnReload: true,
        loading: () => const DelayedSkeleton(child: SkeletonList()),
        error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(onlineChannelsProvider)),
        data: (list) => ListView(
          // Only four cards: build them all, so every card's state (and its tests) exist without scrolling.
          cacheExtent: 100000,
          children: [
            for (final kind in const [ChannelKinds.swiggy, ChannelKinds.zomato, ChannelKinds.own]) ...[
              () {
                OnlineChannel? c;
                for (final x in list) {
                  if (x.kind == kind) c = x;
                }
                if (c == null) {
                  return AppCard(
                    key: ValueKey('onl-set-${kind.toLowerCase()}-missing'),
                    title: onlKindLabel(l, kind),
                    child: Row(
                      children: [
                        Expanded(child: Text(l.onl_set_not_set_up)),
                        AppButton(
                          key: ValueKey('onl-set-${kind.toLowerCase()}-setup'),
                          label: l.onl_set_set_up,
                          variant: AppButtonVariant.primary,
                          onPressed: canEdit ? () => _setUp(context, ref, kind) : null,
                        ),
                      ],
                    ),
                  );
                }
                return OnlineChannelCard(key: ValueKey('onl-set-card-${c.id}'), channel: c, outletCode: code, canEdit: canEdit);
              }(),
              SizedBox(height: t.spacing.md),
            ],
            OnlineCredentialsCard(canEdit: canEdit),
            SizedBox(height: t.spacing.lg),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(title: l.onl_settings_title, breadcrumb: l.onl_breadcrumb_settings),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}
