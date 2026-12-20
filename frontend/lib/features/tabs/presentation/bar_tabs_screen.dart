import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/api_error.dart';
import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../../pos/presentation/pos_order_controller.dart';
import '../data/tabs_models.dart';
import '../data/tabs_repository.dart';
import '../domain/tab_rules.dart';
import 'locker_dialogs.dart';
import 'open_tab_dialog.dart';
import 'tabs_providers.dart';

/// `/tabs`: open bar tabs with their spend against limit, and the bottle locker.
/// Design: BarTabs board. Works on desktop, tablet and phone.
class BarTabsScreen extends ConsumerStatefulWidget {
  const BarTabsScreen({super.key});

  @override
  ConsumerState<BarTabsScreen> createState() => _BarTabsScreenState();
}

enum _Spend { ok, near, over }

enum _TabFilter { open, nearLimit, overLimit, closedToday }

class _BarTabsScreenState extends ConsumerState<BarTabsScreen> {
  _TabFilter _filter = _TabFilter.open;
  String? _bartenderId;

  /// Bottle lockers replace the tab cards while this is on.
  bool _lockers = false;

  void _refresh() => ref.invalidate(tabsPageProvider(_bartenderId));

  /// Runs a repository call. Shows the friendly error and refreshes either way.
  Future<T?> _run<T>(Future<T> Function() call, {String? success}) async {
    try {
      final result = await call();
      if (!mounted) return result;
      if (success != null) showAppToast(context, success);
      _refresh();
      return result;
    } catch (e) {
      if (mounted) {
        showAppToast(context, tabErrorMessage(ApiError.from(e)));
        _refresh();
      }
      return null;
    }
  }

  Future<void> _openTab() async {
    final tab = await showOpenTabDialog(context);
    if (tab == null || !mounted) return;
    _refresh();
    showAppToast(
      context,
      '${tab.number} opened for ${tab.guestName}.',
      actionLabel: 'Add items',
      onAction: () => context.go('/pos/${tab.orderId}'),
    );
  }

  Future<void> _edit(TabView tab) async {
    final updated = await showEditTabDialog(context, tab);
    if (updated == null || !mounted) return;
    _refresh();
    showAppToast(context, '${updated.number} updated.');
  }

  Future<void> _closeAndPay(TabView tab) async {
    final result = await _run(
      () => ref.read(tabsRepositoryProvider).closeTab(tab.id),
    );
    if (result == null || !mounted) return;
    if (result.depositToReturn != '0.00') {
      showAppToast(
        context,
        'Return ${formatWire(result.depositToReturn)} of the deposit to the guest.',
      );
    }
    context.go('/pos/${result.orderId}/pay');
  }

  Future<void> _moveToTable(TabView tab) async {
    final tableId = await showDialog<String>(
      context: context,
      builder: (_) => const _MoveTableDialog(),
    );
    if (tableId == null || !mounted) return;
    await _run(
      () => ref.read(tabsRepositoryProvider).moveToTable(tab.id, tableId: tableId),
      success: '${tab.number} moved to the table.',
    );
  }

  Future<void> _void(TabView tab) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Void ${tab.number}?',
      message: 'This empty tab closes and leaves the list.',
      confirmLabel: 'Void tab',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref.read(tabsRepositoryProvider).voidTab(tab.id, reason: 'Voided from the bar tabs list'),
      success: '${tab.number} voided.',
    );
  }

  static String _filterLabel(_TabFilter f) => switch (f) {
        _TabFilter.open => 'Open',
        _TabFilter.nearLimit => 'Near limit',
        _TabFilter.overLimit => 'Over limit',
        _TabFilter.closedToday => 'Closed today',
      };

  static List<TabView> _visible(List<TabView> items, _TabFilter filter) => switch (filter) {
        _TabFilter.open => [for (final t in items) if (t.isOpen) t],
        _TabFilter.nearLimit => [for (final t in items) if (t.isOpen && _health(t) == _Spend.near) t],
        _TabFilter.overLimit => [for (final t in items) if (t.isOpen && _health(t) == _Spend.over) t],
        _TabFilter.closedToday => [for (final t in items) if (t.isClosed) t],
      };

  static _Spend _health(TabView tab) {
    final limit = tab.tabLimitValue;
    if (limit > 0 && tab.spentValue > limit) return _Spend.over;
    if (tab.nearLimit) return _Spend.near;
    return _Spend.ok;
  }

  static String _linkText(TabView tab) {
    final label = tab.linkLabel;
    if (label != null && label.isNotEmpty) return label;
    final table = tab.table;
    if (table != null) return table.name;
    if (tab.linkType == TabLinkTypes.none) return '';
    return linkTypeLabel(tab.linkType);
  }

  /// The quiet line under the name: how close to the limit, else how it is secured.
  static String _subtitle(TabView tab) {
    final limit = tab.tabLimitValue;
    final link = _linkText(tab);
    final String main;
    if (tab.isClosed) {
      main = 'Closed';
    } else if (_health(tab) == _Spend.over) {
      main = 'Over limit by ${formatRupees(tab.spentValue - limit)}';
    } else if (_health(tab) == _Spend.near && limit > 0) {
      main = '${(tab.spentValue * 100 / limit).round()}% of limit';
    } else {
      main = tab.security == TabSecurities.none ? '' : tab.securityLabel;
    }
    return [main, link].where((x) => x.isNotEmpty).join(' · ');
  }

  /// Everything except Add drinks, behind the "more" button.
  Widget _menu(TabView tab, {required bool canEdit}) {
    final atSeat = tab.linkType == TabLinkTypes.barSeat || tab.linkType == TabLinkTypes.table;
    return PopupMenuButton<String>(
      key: ValueKey('tab-menu-${tab.id}'),
      tooltip: 'More for ${tab.number}',
      icon: const Icon(Icons.more_horiz),
      onSelected: (v) => switch (v) {
        'edit' => _edit(tab),
        'pay' => _closeAndPay(tab),
        'move' => _moveToTable(tab),
        'void' => _void(tab),
        _ => null,
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'edit', child: Text('Edit tab')),
        if (atSeat)
          const PopupMenuItem(value: 'pay', child: Text('Close & pay'))
        else
          const PopupMenuItem(value: 'move', child: Text('Move to table')),
        if (tab.spentValue == 0) const PopupMenuItem(value: 'void', child: Text('Void tab')),
      ],
    );
  }

  Widget _meter(TabView tab) {
    final t = context.tokens;
    final limit = tab.tabLimitValue;
    final health = _health(tab);
    final colour = switch (health) {
      _Spend.ok => t.color.background.success,
      _Spend.near => t.color.background.warning,
      _Spend.over => t.color.background.danger,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(t.radius.pill),
      child: LinearProgressIndicator(
        key: ValueKey('tab-meter-${tab.id}'),
        value: limit <= 0 ? 0 : (tab.spentValue / limit).clamp(0, 1).toDouble(),
        minHeight: TabTokens.meterHeight,
        color: colour,
        backgroundColor: t.color.border.subtle,
      ),
    );
  }

  /// Icon + word for near and over limit, so the meter colour is never alone.
  Widget? _badge(TabView tab) => switch (_health(tab)) {
        _ when tab.isClosed => const StatusBadge(label: 'Closed'),
        _Spend.near => const StatusBadge(label: 'Near limit', tone: StatusTone.warning),
        _Spend.over => const StatusBadge(label: 'Over limit', tone: StatusTone.danger),
        _Spend.ok => null,
      };

  /// Tablet and web: amount, meter and one big Add drinks.
  Widget _tabCard(TabView tab, {required bool canEdit}) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final badge = _badge(tab);
    final limit = tab.tabLimitValue;
    return Container(
      key: ValueKey('tab-card-${tab.id}'),
      padding: EdgeInsets.all(t.spacing.md),
      decoration: BoxDecoration(
        color: context.pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: context.pos.cardBorder, width: t.borderWidth.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tab.number} · ${tab.guestName}',
                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    Text(_subtitle(tab),
                        style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (tab.isOpen && canEdit) _menu(tab, canEdit: canEdit),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(formatRupees(tab.spentValue),
                          key: ValueKey('tab-spent-${tab.id}'),
                          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      if (limit > 0) ...[
                        SizedBox(width: t.spacing.xs),
                        Text('of ${formatRupees(limit)}',
                            style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size)),
                      ],
                    ],
                  ),
                ),
              ),
              if (badge != null) badge,
            ],
          ),
          SizedBox(height: t.spacing.sm),
          _meter(tab),
          if (tab.isOpen && canEdit) ...[
            SizedBox(height: t.spacing.md),
            AppButton(
              key: ValueKey('tab-add-${tab.id}'),
              label: 'Add drinks',
              icon: Icons.add,
              size: AppControlSize.lg,
              variant: AppButtonVariant.primary,
              onPressed: () => context.go('/pos/${tab.orderId}'),
            ),
          ],
        ],
      ),
    );
  }

  /// Phone: one compact row per tab; tapping it adds drinks.
  Widget _tabRow(TabView tab, {required bool canEdit}) {
    final t = context.tokens;
    final badge = _badge(tab);
    return Material(
      color: context.pos.card,
      borderRadius: BorderRadius.circular(t.radius.lg),
      child: InkWell(
        key: ValueKey('tab-card-${tab.id}'),
        borderRadius: BorderRadius.circular(t.radius.lg),
        onTap: tab.isOpen && canEdit ? () => context.go('/pos/${tab.orderId}') : null,
        child: Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.xs, t.spacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${tab.number} · ${tab.guestName}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  Text(formatRupees(tab.spentValue),
                      key: ValueKey('tab-spent-${tab.id}'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (tab.isOpen && canEdit) _menu(tab, canEdit: canEdit) else SizedBox(width: t.spacing.sm),
                ],
              ),
              Padding(padding: EdgeInsets.only(right: t.spacing.sm), child: _meter(tab)),
              SizedBox(height: t.spacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(_subtitle(tab),
                        style: TextStyle(color: t.color.content.secondary, fontSize: t.typography.caption.size),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  if (badge != null) Padding(padding: EdgeInsets.only(right: t.spacing.sm), child: badge),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _openTabsBody(List<TabView> all, {required bool canEdit}) {
    final t = context.tokens;
    final visible = _visible(all, _filter);
    if (visible.isEmpty) {
      return EmptyState(
        title: _filter == _TabFilter.open ? 'No open tabs' : 'No tabs here',
        message: 'Open a tab for a guest and it shows here.',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < TabTokens.cardsFrom) {
          return ListView.separated(
            padding: EdgeInsets.only(bottom: TabTokens.fabClearance),
            itemCount: visible.length,
            separatorBuilder: (_, __) => SizedBox(height: t.spacing.sm),
            itemBuilder: (_, i) => _tabRow(visible[i], canEdit: canEdit),
          );
        }
        final columns = (constraints.maxWidth / TabTokens.cardMinWidth).floor().clamp(1, 4);
        final width = (constraints.maxWidth - t.spacing.md * (columns - 1)) / columns;
        return SingleChildScrollView(
          child: Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [
              for (final tab in visible) SizedBox(width: width, child: _tabCard(tab, canEdit: canEdit)),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final canView = can(ref, Perm.salesTabOpen, AccessLevel.view);
    final canEdit = can(ref, Perm.salesTabOpen, AccessLevel.limited);

    // A near-limit warning from the server refreshes the list and says so.
    ref.listen(realtimeEventProvider(RealtimeEvents.tabNearLimit), (_, next) {
      final event = next.valueOrNull;
      if (event == null) return;
      _refresh();
      final number = event.payload['number'];
      showAppToast(context, number == null ? 'A tab is near its limit.' : 'Tab $number is near its limit.');
    });

    final wide = MediaQuery.sizeOf(context).width >= TabTokens.cardsFrom;
    final page = ref.watch(tabsPageProvider(_bartenderId)).valueOrNull;
    final open = [for (final x in page?.items ?? const <TabView>[]) if (x.isOpen) x];
    final running = open.fold<num>(0, (sum, x) => sum + x.spentValue);
    final body = !canView
        ? const EmptyState(title: "You can't see bar tabs on this device.")
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.md, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_lockers ? 'Bottle lockers' : 'Bar tabs',
                              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                          if (!_lockers && page != null)
                            Text(
                              '${open.length} open · ${formatRupees(running)} running',
                              key: const ValueKey('tabs-summary'),
                              style: TextStyle(color: t.color.content.secondary),
                            ),
                        ],
                      ),
                    ),
                    AppButton(
                      key: const ValueKey('tabs-lockers'),
                      label: _lockers ? 'Bar tabs' : 'Bottle lockers',
                      icon: _lockers ? Icons.local_bar_outlined : Icons.liquor_outlined,
                      variant: AppButtonVariant.secondary,
                      onPressed: () => setState(() => _lockers = !_lockers),
                    ),
                    if (canEdit && wide && !_lockers) ...[
                      SizedBox(width: t.spacing.sm),
                      AppButton(
                        key: const ValueKey('tabs-open'),
                        label: 'Open tab',
                        icon: Icons.add,
                        variant: AppButtonVariant.primary,
                        onPressed: _openTab,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: _lockers
                    ? _LockerTab(canEdit: canEdit)
                    : _OpenTabsPane(
                        filterLabel: (f) {
                          final items = page?.items;
                          if (items == null) return _filterLabel(f);
                          return '${_filterLabel(f)} ${_visible(items, f).length}';
                        },
                        filter: _filter,
                        bartenderId: _bartenderId,
                        onFilter: (f) => setState(() => _filter = f),
                        onBartender: (id) => setState(() => _bartenderId = id),
                        onRetry: _refresh,
                        bodyBuilder: (items) => _openTabsBody(items, canEdit: canEdit),
                      ),
              ),
            ],
          );

    return DensityScope(
      density: AppDensity.pos,
      child: Scaffold(
        floatingActionButton: canView && canEdit && !wide && !_lockers
            ? FloatingActionButton.extended(
                key: const ValueKey('tabs-open'),
                onPressed: _openTab,
                icon: const Icon(Icons.add),
                label: const Text('Open tab'),
              )
            : null,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: t.spacing.xs),
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Filter chips, bartender filter and the tab list for the "Open tabs" tab.
class _OpenTabsPane extends ConsumerWidget {
  const _OpenTabsPane({
    required this.filterLabel,
    required this.filter,
    required this.bartenderId,
    required this.onFilter,
    required this.onBartender,
    required this.onRetry,
    required this.bodyBuilder,
  });

  final String Function(_TabFilter) filterLabel;
  final _TabFilter filter;
  final String? bartenderId;
  final ValueChanged<_TabFilter> onFilter;
  final ValueChanged<String?> onBartender;
  final VoidCallback onRetry;
  final Widget Function(List<TabView>) bodyBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final page = ref.watch(tabsPageProvider(bartenderId));
    final staff = ref.watch(managerStaffProvider).valueOrNull ?? const [];
    final staffIds = {for (final s in staff) s.userId};

    return Padding(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: TabTokens.filterBarWidth),
                child: AppSegmentedBar(
                  key: const ValueKey('tabs-filter'),
                  maxWidth: TabTokens.filterBarWidth,
                  minSegmentWidth: TabTokens.filterMinSegment,
                  segments: [
                    for (final f in _TabFilter.values)
                      AppSegment(
                        key: ValueKey('tabs-filter-${f.name}'),
                        label: filterLabel(f),
                        selected: filter == f,
                        onTap: () => onFilter(f),
                      ),
                  ],
                ),
              ),
              if (staff.isNotEmpty)
                SizedBox(
                  width: TabTokens.bartenderWidth,
                  child: AppSelect<String?>(
                    label: 'Bartender',
                    value: staffIds.contains(bartenderId) || bartenderId == null ? bartenderId : null,
                    items: [
                      const AppSelectItem<String?>(null, 'All bartenders'),
                      for (final s in staff) AppSelectItem<String?>(s.userId, s.displayName),
                    ],
                    onChanged: onBartender,
                  ),
                ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          Expanded(
            child: page.when(
              loading: () => const DelayedSkeleton(child: SkeletonList()),
              error: (e, _) => ErrorState(message: ApiError.from(e).message, onRetry: onRetry),
              data: (data) => bodyBuilder(data.items),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Bottle locker" tab: stored bottles with serve, edit and remove.
class _LockerTab extends ConsumerStatefulWidget {
  const _LockerTab({required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<_LockerTab> createState() => _LockerTabState();
}

class _LockerTabState extends ConsumerState<_LockerTab> {
  String _search = '';

  Future<void> _store() async {
    final locker = await showStoreBottleDialog(context);
    if (locker == null || !mounted) return;
    ref.invalidate(lockersProvider);
    showAppToast(context, '${locker.bottleName} stored for ${locker.guestLabel}.');
  }

  Future<void> _serve(LockerView locker) async {
    final updated = await showServeBottleDialog(context, locker);
    if (updated == null || !mounted) return;
    ref.invalidate(lockersProvider);
    showAppToast(context, '${updated.remainingMl} ml left in ${updated.bottleName}.');
  }

  Future<void> _edit(LockerView locker) async {
    final updated = await showEditLockerDialog(context, locker);
    if (updated == null || !mounted) return;
    ref.invalidate(lockersProvider);
  }

  Future<void> _remove(LockerView locker) async {
    final updated = await showRemoveLockerDialog(context, locker);
    if (updated == null || !mounted) return;
    ref.invalidate(lockersProvider);
    showAppToast(context, '${updated.bottleName} removed.');
  }

  List<AppColumn<LockerView>> _columns() => [
        AppColumn<LockerView>(label: 'Guest', cell: (l) => Text(l.guestLabel)),
        AppColumn<LockerView>(label: 'Bottle', cell: (l) => Text(l.bottleName)),
        AppColumn<LockerView>(
          label: 'Remaining',
          numeric: true,
          width: 110,
          cell: (l) => Text('${l.remainingMl} ml'),
        ),
        AppColumn<LockerView>(
          label: 'Stored',
          width: 100,
          cell: (l) => Text(l.storedAt == null ? '—' : shortDate(l.storedAt!.toLocal())),
        ),
        AppColumn<LockerView>(
          label: 'Expires',
          width: 150,
          cell: (l) => Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.expiresAt == null ? '—' : shortDate(l.expiresAt!)),
              if (l.expired) const StatusBadge(label: 'Expired', tone: StatusTone.danger),
            ],
          ),
        ),
        AppColumn<LockerView>(
          label: 'Actions',
          width: 300,
          cell: (l) => !widget.canEdit
              ? const SizedBox.shrink()
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      label: 'Serve',
                      size: AppControlSize.md,
                      variant: AppButtonVariant.primary,
                      onPressed: () => _serve(l),
                    ),
                    AppButton(
                      label: 'Edit',
                      size: AppControlSize.md,
                      variant: AppButtonVariant.ghost,
                      onPressed: () => _edit(l),
                    ),
                    AppButton(
                      label: 'Remove',
                      size: AppControlSize.md,
                      variant: AppButtonVariant.ghost,
                      onPressed: () => _remove(l),
                    ),
                  ],
                ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final lockers = ref.watch(lockersProvider);
    return Padding(
      padding: EdgeInsets.all(t.spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: AppButton(
              label: 'Store bottle',
              variant: AppButtonVariant.primary,
              onPressed: widget.canEdit ? _store : null,
            ),
          ),
          SizedBox(height: t.spacing.md),
          Expanded(
            child: lockers.when(
              loading: () => const DelayedSkeleton(child: SkeletonList()),
              error: (e, _) => ErrorState(
                message: ApiError.from(e).message,
                onRetry: () => ref.invalidate(lockersProvider),
              ),
              data: (items) {
                final query = _search.toLowerCase();
                final rows = [
                  for (final l in items)
                    if (query.isEmpty ||
                        l.guestName.toLowerCase().contains(query) ||
                        l.bottleName.toLowerCase().contains(query))
                      l,
                ];
                return ListView(
                  children: [
                    AppDataTable<LockerView>(
                      columns: _columns(),
                      rows: rows,
                      searchHint: 'Search guest or bottle',
                      onSearch: (s) => setState(() => _search = s),
                      empty: const EmptyState(
                        title: 'No bottles stored',
                        message: 'Store a bottle when a guest leaves one for next time.',
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Picks a free table for a queue or walk-in tab. Resolves to the table id.
class _MoveTableDialog extends ConsumerStatefulWidget {
  const _MoveTableDialog();

  @override
  ConsumerState<_MoveTableDialog> createState() => _MoveTableDialogState();
}

class _MoveTableDialogState extends ConsumerState<_MoveTableDialog> {
  String? _tableId;

  @override
  Widget build(BuildContext context) {
    final tables = ref.watch(posTablesProvider);
    return PosDialogFrame(
      title: 'Move to table',
      subtitle: 'The tab and its order move to the table.',
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'Move',
          variant: AppButtonVariant.primary,
          onPressed: _tableId == null ? null : () => Navigator.of(context).pop(_tableId),
        ),
      ],
      child: tables.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => InlineAlert(message: ApiError.from(e).message),
        data: (items) => AppSelect<String?>(
          label: 'Table',
          value: _tableId,
          items: [
            for (final table in items)
              if (table.isFree) AppSelectItem<String?>(table.id, table.name),
          ],
          onChanged: (v) => setState(() => _tableId = v),
        ),
      ),
    );
  }
}
