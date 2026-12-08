import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/online_models.dart';
import '../data/online_providers.dart';
import '../data/online_repository.dart';
import '../domain/online_rules.dart';
import 'online_l10n.dart';

/// Width from which the menu is a table instead of cards.
const _tableMinWidth = 1000.0;

enum _MenuTab { menu, log }

/// `/online/menu`: the channel menu. Pick a channel; see every product's outlet price, the channel
/// price (override it per item), whether it is listed and what blocks it (no image, no food type).
/// Publish sends the menu to the platform; the Sync log tab shows every call and lets a failed one retry.
/// Needs `online.manage`.
class ChannelMenuScreen extends ConsumerStatefulWidget {
  const ChannelMenuScreen({super.key});

  @override
  ConsumerState<ChannelMenuScreen> createState() => _ChannelMenuScreenState();
}

class _ChannelMenuScreenState extends ConsumerState<ChannelMenuScreen> {
  String? _channelId;
  _MenuTab _tab = _MenuTab.menu;
  bool _onlyProblems = false;
  final Map<String, ChannelMenuChange> _pending = {};
  int _generation = 0;
  bool _saving = false;
  bool _publishing = false;
  String? _error;

  String _itemKey(ChannelMenuItem i) => '${i.productId}-${i.variantId}';

  /// Records an edit of the override text. Blank clears the override.
  void _setOverride(ChannelMenuItem i, String text) {
    final blank = text.trim().isEmpty;
    if (!blank && !isMoney(text)) return;
    final k = _itemKey(i);
    final old = _pending[k];
    final original = i.override == null ? null : paise(i.override!);
    final edited = blank ? null : paise(text);
    final priceSame = original == edited;
    setState(() {
      if (priceSame && old?.listed == null) {
        _pending.remove(k);
        return;
      }
      _pending[k] = ChannelMenuChange(
        productId: i.productId,
        variantId: i.variantId,
        price: priceSame || blank ? null : paiseText(edited!),
        clearPrice: !priceSame && blank,
        listed: old?.listed,
      );
    });
  }

  void _setListed(ChannelMenuItem i, bool listed) {
    final k = _itemKey(i);
    final old = _pending[k];
    final same = listed == i.listed;
    setState(() {
      final hasPrice = old != null && (old.price != null || old.clearPrice);
      if (same && !hasPrice) {
        _pending.remove(k);
        return;
      }
      _pending[k] = ChannelMenuChange(
        productId: i.productId,
        variantId: i.variantId,
        price: old?.price,
        clearPrice: old?.clearPrice ?? false,
        listed: same ? null : listed,
      );
    });
  }

  Future<void> _save(String channelId) async {
    final l = context.onlL10n;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(onlineRepositoryProvider).saveMenu(channelId, _pending.values.toList());
      final n = _pending.length;
      _pending.clear();
      _generation++;
      ref.invalidate(channelMenuProvider(channelId));
      if (mounted) showAppToast(context, l.onl_menu_saved(n));
    } catch (e) {
      if (mounted) setState(() => _error = onlErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish(String channelId) async {
    final l = context.onlL10n;
    setState(() {
      _publishing = true;
      _error = null;
    });
    try {
      await ref.read(onlineRepositoryProvider).publish(channelId);
      _publishedOk(channelId);
    } catch (e) {
      final err = e is ApiError ? e : null;
      if (err != null && err.code == 'MENU_HAS_PROBLEMS') {
        final names = <String>[
          for (final x in (err.details?['items'] as List? ?? const []))
            if (x is Map) (x['name'] ?? x['productId'] ?? '').toString(),
        ];
        if (!mounted) return;
        final force = await showDialog<bool>(context: context, builder: (_) => _ForceDialog(names: names));
        if (force == true && mounted) {
          try {
            await ref.read(onlineRepositoryProvider).publish(channelId, force: true);
            _publishedOk(channelId);
          } catch (e2) {
            if (mounted) setState(() => _error = onlErrorMessage(l, e2));
          }
        }
      } else if (mounted) {
        setState(() => _error = onlErrorMessage(l, e));
      }
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  void _publishedOk(String channelId) {
    ref.invalidate(syncJobsProvider(channelId));
    ref.invalidate(onlineChannelsProvider);
    if (mounted) showAppToast(context, context.onlL10n.onl_menu_published);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final canView = can(ref, Perm.onlineManage, AccessLevel.view);
    final canEdit = can(ref, Perm.onlineManage, AccessLevel.edit);
    final channels = ref.watch(onlineChannelsProvider);

    Widget body;
    if (!canView) {
      body = EmptyState(title: l.onl_no_access);
    } else if (channels.hasError && !channels.hasValue) {
      body = ErrorState(message: onlErrorMessage(l, channels.error!), onRetry: () => ref.invalidate(onlineChannelsProvider));
    } else if (!channels.hasValue) {
      body = const DelayedSkeleton(child: SkeletonList());
    } else if (channels.requireValue.isEmpty) {
      body = EmptyState(title: l.onl_menu_no_channels, message: l.onl_menu_no_channels_hint, icon: Icons.storefront_outlined);
    } else {
      final list = channels.requireValue;
      final selected = list.any((c) => c.id == _channelId) ? _channelId! : list.first.id;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              SizedBox(
                width: 260,
                child: AppSelect<String>(
                  key: const ValueKey('onl-menu-channel'),
                  label: l.onl_menu_channel,
                  value: selected,
                  items: [for (final c in list) AppSelectItem(c.id, onlKindLabel(l, c.kind))],
                  onChanged: (v) => setState(() {
                    _channelId = v;
                    _generation++;
                    _pending.clear();
                    _error = null;
                  }),
                ),
              ),
              _TabBar(
                selected: _tab,
                labels: {_MenuTab.menu: l.onl_menu_tab_menu, _MenuTab.log: l.onl_menu_tab_log},
                onSelect: (v) => setState(() => _tab = v),
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          if (_error != null) ...[
            InlineAlert(key: const ValueKey('onl-menu-error'), message: _error!),
            SizedBox(height: t.spacing.sm),
          ],
          Expanded(
            child: _tab == _MenuTab.menu
                ? _MenuView(
                    channelId: selected,
                    canEdit: canEdit,
                    onlyProblems: _onlyProblems,
                    onOnlyProblems: (v) => setState(() => _onlyProblems = v),
                    pending: _pending,
                    generation: _generation,
                    onOverride: _setOverride,
                    onListed: _setListed,
                  )
                : _SyncLog(channelId: selected, canEdit: canEdit),
          ),
          if (_tab == _MenuTab.menu && canEdit) _bottomBar(l, t, selected),
        ],
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(title: l.onl_menu_title, breadcrumb: l.onl_breadcrumb_menu),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(AppLocalizations l, ThemeTokens t, String channelId) {
    final dirty = _pending.isNotEmpty;
    return Container(
      margin: EdgeInsets.only(top: t.spacing.sm),
      padding: EdgeInsets.all(t.spacing.sm),
      decoration: BoxDecoration(
        color: t.color.background.raised,
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: Wrap(
        spacing: t.spacing.sm,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.end,
        children: [
          Text(
            dirty ? l.onl_menu_pending(_pending.length) : l.onl_menu_publish_hint,
            key: const ValueKey('onl-menu-pending'),
            style: TextStyle(color: t.color.content.secondary),
          ),
          if (dirty)
            AppButton(
              key: const ValueKey('onl-menu-discard'),
              label: l.onl_discard,
              variant: AppButtonVariant.ghost,
              onPressed: () => setState(() {
                _pending.clear();
                _generation++;
              }),
            ),
          if (dirty)
            AppButton(
              key: const ValueKey('onl-menu-save'),
              label: l.onl_save,
              loading: _saving,
              onPressed: () => _save(channelId),
            ),
          AppButton(
            key: const ValueKey('onl-menu-publish'),
            label: l.onl_menu_publish,
            icon: Icons.cloud_upload_outlined,
            variant: AppButtonVariant.primary,
            loading: _publishing,
            onPressed: dirty ? null : () => _publish(channelId),
          ),
        ],
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.labels, required this.onSelect});

  final _MenuTab selected;
  final Map<_MenuTab, String> labels;
  final ValueChanged<_MenuTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      spacing: t.spacing.sm,
      children: [
        for (final tab in _MenuTab.values)
          PosChoiceChip(
            key: ValueKey('onl-menu-tab-${tab.name}'),
            label: labels[tab]!,
            selected: tab == selected,
            onTap: () => onSelect(tab),
          ),
      ],
    );
  }
}

/// "These items have problems" confirm before a forced publish. Resolves to true to publish anyway.
class _ForceDialog extends StatelessWidget {
  const _ForceDialog({required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    return PosDialogFrame(
      width: 480,
      title: l.onl_menu_force_title,
      subtitle: l.onl_menu_force_message(names.length),
      actions: [
        AppButton(
          key: const ValueKey('onl-menu-force-cancel'),
          label: l.onl_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('onl-menu-force-confirm'),
          label: l.onl_menu_force_confirm,
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final n in names)
            Padding(
              padding: EdgeInsets.only(bottom: t.spacing.xs),
              child: Text('• $n', key: ValueKey('onl-menu-force-item-$n')),
            ),
        ],
      ),
    );
  }
}

class _MenuView extends ConsumerWidget {
  const _MenuView({
    required this.channelId,
    required this.canEdit,
    required this.onlyProblems,
    required this.onOnlyProblems,
    required this.pending,
    required this.generation,
    required this.onOverride,
    required this.onListed,
  });

  final String channelId;
  final bool canEdit;
  final bool onlyProblems;
  final ValueChanged<bool> onOnlyProblems;
  final Map<String, ChannelMenuChange> pending;

  /// Changes when the pending edits are dropped, so the price boxes start over.
  final int generation;
  final void Function(ChannelMenuItem, String) onOverride;
  final void Function(ChannelMenuItem, bool) onListed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final menu = ref.watch(channelMenuProvider(channelId));
    return menu.when(
      skipLoadingOnReload: true,
      loading: () => const DelayedSkeleton(child: SkeletonList()),
      error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(channelMenuProvider(channelId))),
      data: (m) {
        final items = [for (final i in m.items) if (!onlyProblems || i.problems.isNotEmpty) i];
        return LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= _tableMinWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: t.spacing.md,
                  runSpacing: t.spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(l.onl_menu_summary(m.listed, m.problems), key: const ValueKey('onl-menu-summary')),
                    PosChoiceChip(
                      key: const ValueKey('onl-menu-problems-only'),
                      label: l.onl_menu_problems_only,
                      selected: onlyProblems,
                      onTap: () => onOnlyProblems(!onlyProblems),
                    ),
                  ],
                ),
                SizedBox(height: t.spacing.sm),
                if (wide) _headerRow(l, t),
                Expanded(
                  child: items.isEmpty
                      ? EmptyState(title: onlyProblems ? l.onl_menu_no_problems : l.onl_menu_empty, icon: Icons.restaurant_menu_outlined)
                      : ListView.builder(
                          key: ValueKey('onl-menu-list-$generation'),
                          itemCount: items.length,
                          itemBuilder: (_, i) => _MenuRow(
                            key: ValueKey('onl-menu-row-${items[i].productId}-${items[i].variantId}'),
                            item: items[i],
                            wide: wide,
                            canEdit: canEdit,
                            pending: pending['${items[i].productId}-${items[i].variantId}'],
                            onOverride: onOverride,
                            onListed: onListed,
                          ),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _headerRow(AppLocalizations l, ThemeTokens t) {
    final style = TextStyle(color: t.color.content.secondary, fontWeight: FontWeight.w600, fontSize: 12);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.xs),
      color: t.color.background.surface,
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(l.onl_menu_col_item, style: style)),
          Expanded(flex: 2, child: Text(l.onl_menu_col_outlet_price, style: style)),
          Expanded(flex: 3, child: Text(l.onl_menu_col_channel_price, style: style)),
          Expanded(flex: 2, child: Text(l.onl_menu_col_listed, style: style)),
          Expanded(flex: 4, child: Text(l.onl_menu_col_problems, style: style)),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    super.key,
    required this.item,
    required this.wide,
    required this.canEdit,
    required this.pending,
    required this.onOverride,
    required this.onListed,
  });

  final ChannelMenuItem item;
  final bool wide;
  final bool canEdit;
  final ChannelMenuChange? pending;
  final void Function(ChannelMenuItem, String) onOverride;
  final void Function(ChannelMenuItem, bool) onListed;

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final t = context.tokens;
    final k = '${item.productId}-${item.variantId}';
    final listed = pending?.listed ?? item.listed;

    final priceField = _PriceField(
      key: ValueKey('onl-menu-price-$k'),
      item: item,
      pending: pending,
      enabled: canEdit,
      onChanged: (v) => onOverride(item, v),
    );
    final listedSwitch = Switch(
      key: ValueKey('onl-menu-listed-$k'),
      value: listed,
      onChanged: canEdit ? (v) => onListed(item, v) : null,
    );
    final problems = Wrap(
      spacing: t.spacing.xs,
      runSpacing: t.spacing.xs,
      children: [
        for (final p in item.problems)
          KeyedSubtree(
            key: ValueKey('onl-menu-problem-$k-$p'),
            child: StatusBadge(label: onlProblemLabel(l, p), tone: StatusTone.warning),
          ),
      ],
    );
    final foodType = item.foodType == null ? null : onlFoodTypeLabel(l, item.foodType);

    return Container(
      margin: EdgeInsets.only(bottom: wide ? 0 : t.spacing.sm),
      padding: EdgeInsets.all(wide ? t.spacing.sm : t.spacing.md),
      decoration: BoxDecoration(
        color: wide ? null : t.color.background.raised,
        borderRadius: wide ? null : BorderRadius.circular(t.radius.md),
        border: wide
            ? Border(bottom: BorderSide(color: t.color.border.subtle, width: t.borderWidth.hairline))
            : Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text([item.category, if (foodType != null) foodType].where((s) => s.isNotEmpty).join(' · '),
                          style: TextStyle(color: t.color.content.secondary, fontSize: 12)),
                    ],
                  ),
                ),
                Expanded(flex: 2, child: Text(formatWire(item.outletPrice, alwaysPaise: true))),
                Expanded(flex: 3, child: Padding(padding: const EdgeInsets.only(right: 12), child: priceField)),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: listedSwitch)),
                Expanded(flex: 4, child: problems),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  [item.category, if (foodType != null) foodType, l.onl_menu_outlet_price(formatWire(item.outletPrice, alwaysPaise: true))]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
                  style: TextStyle(color: t.color.content.secondary),
                ),
                SizedBox(height: t.spacing.sm),
                priceField,
                Row(
                  children: [
                    Expanded(child: Text(l.onl_menu_col_listed)),
                    listedSwitch,
                  ],
                ),
                if (item.problems.isNotEmpty) problems,
              ],
            ),
    );
  }
}

/// The channel price: the box holds the override (empty = the computed price shown as the hint).
class _PriceField extends StatefulWidget {
  const _PriceField({super.key, required this.item, required this.pending, required this.enabled, required this.onChanged});

  final ChannelMenuItem item;
  final ChannelMenuChange? pending;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  State<_PriceField> createState() => _PriceFieldState();
}

class _PriceFieldState extends State<_PriceField> {
  late final TextEditingController _c = TextEditingController(text: _initial());

  String _initial() {
    final p = widget.pending;
    if (p != null && (p.price != null || p.clearPrice)) return p.price ?? '';
    return widget.item.override ?? '';
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.onlL10n;
    final bad = _c.text.trim().isNotEmpty && !isMoney(_c.text);
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: AppTextField(
        label: l.onl_menu_col_channel_price,
        controller: _c,
        hint: formatWire(widget.item.channelPrice, alwaysPaise: true),
        errorText: bad ? l.onl_set_err_amount : null,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        prefix: const Padding(padding: EdgeInsets.only(left: 12), child: Text('₹')),
        onChanged: (v) {
          widget.onChanged(v);
          setState(() {});
        },
      ),
    );
  }
}

class _SyncLog extends ConsumerWidget {
  const _SyncLog({required this.channelId, required this.canEdit});

  final String channelId;
  final bool canEdit;

  Future<void> _retry(BuildContext context, WidgetRef ref, SyncJob j) async {
    final l = context.onlL10n;
    try {
      await ref.read(onlineRepositoryProvider).retryJob(j.id);
      ref.invalidate(syncJobsProvider(channelId));
      if (context.mounted) showAppToast(context, l.onl_sync_retried);
    } catch (e) {
      if (context.mounted) showAppToast(context, onlErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.onlL10n;
    final t = context.tokens;
    final jobs = ref.watch(syncJobsProvider(channelId));
    return jobs.when(
      skipLoadingOnReload: true,
      loading: () => const DelayedSkeleton(child: SkeletonList()),
      error: (e, _) => ErrorState(message: onlErrorMessage(l, e), onRetry: () => ref.invalidate(syncJobsProvider(channelId))),
      data: (list) {
        if (list.isEmpty) return EmptyState(title: l.onl_sync_empty, icon: Icons.sync_outlined);
        return ListView(
          key: const ValueKey('onl-sync-list'),
          children: [
            for (final j in list)
              Container(
                key: ValueKey('onl-sync-job-${j.id}'),
                margin: EdgeInsets.only(bottom: t.spacing.sm),
                padding: EdgeInsets.all(t.spacing.md),
                decoration: BoxDecoration(
                  color: t.color.background.raised,
                  borderRadius: BorderRadius.circular(t.radius.md),
                  border: Border.all(color: t.color.border.standard, width: t.borderWidth.hairline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: t.spacing.sm,
                            runSpacing: t.spacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(onlSyncKindLabel(l, j.kind), style: const TextStyle(fontWeight: FontWeight.w600)),
                              KeyedSubtree(
                                key: ValueKey('onl-sync-status-${j.id}'),
                                child: StatusBadge(label: onlSyncStatusLabel(l, j.status), tone: onlSyncTone(j.status)),
                              ),
                              if (j.orderNumber != null) Text(j.orderNumber!),
                            ],
                          ),
                          Text(
                            [
                              l.onl_sync_attempts(j.attempts),
                              if (j.createdAt != null) onlClock(j.createdAt!),
                            ].join(' · '),
                            style: TextStyle(color: t.color.content.secondary),
                          ),
                          if (j.lastError != null && j.lastError!.isNotEmpty)
                            Text(j.lastError!, style: TextStyle(color: t.color.content.danger)),
                        ],
                      ),
                    ),
                    if (j.status == SyncStatus.failed && canEdit)
                      AppButton(
                        key: ValueKey('onl-sync-retry-${j.id}'),
                        label: l.onl_sync_retry,
                        size: AppControlSize.sm,
                        onPressed: () => _retry(context, ref, j),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
