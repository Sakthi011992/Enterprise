import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/entitlements/subscription_banner.dart' show NavUpgradeChip, entitledNavProvider;
import '../../../core/shell/nav_registry.dart';
import '../../../core/shell/nav_sections.dart';
import '../../../core/theme/nav_tokens.dart';
import '../../../core/ui/ui.dart';

/// Settings home (`/settings`): a search box and one card per area. Each row
/// opens the existing settings page. Cards with no allowed rows are hidden.
///
/// See agents/designer/designs/navigation/HANDOFF.md, "Settings home".
class SettingsHomeScreen extends ConsumerStatefulWidget {
  const SettingsHomeScreen({super.key});

  @override
  ConsumerState<SettingsHomeScreen> createState() => _SettingsHomeScreenState();
}

/// Rows of [area] in [visible] that match [query] (label or keywords).
List<NavItem> settingsRowsFor(SettingsArea area, List<NavItem> visible, String query) {
  final q = query.trim().toLowerCase();
  final byId = {for (final i in visible) i.id: i};
  return [
    for (final id in area.pageIds)
      if (byId[id] != null &&
          (q.isEmpty ||
              byId[id]!.label.toLowerCase().contains(q) ||
              byId[id]!.keywords.contains(q) ||
              area.label.toLowerCase().contains(q)))
        byId[id]!,
  ];
}

class _SettingsHomeScreenState extends ConsumerState<SettingsHomeScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final nav = ref.watch(entitledNavProvider);
    final visible = nav.items;
    final query = _search.text;
    final total = settingsPages(visible).length;
    final cards = <(SettingsArea, List<NavItem>)>[
      for (final area in settingsAreas)
        if (settingsRowsFor(area, visible, query) case final rows when rows.isNotEmpty) (area, rows),
    ];
    final areaCount = settingsAreas.where((a) => settingsRowsFor(a, visible, '').isNotEmpty).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = constraints.maxWidth < NavTokens.railBreakpoint ? t.spacing.sm : t.spacing.md;
        final columns = (constraints.maxWidth / NavTokens.settingsCardMinWidth)
            .floor()
            .clamp(1, NavTokens.settingsMaxColumns);
        return ListView(
          padding: EdgeInsets.only(bottom: t.spacing.lg),
          children: [
            const PageHeader(title: 'Settings'),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: Text(
                '$total settings in $areaCount areas · search finds any setting',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: t.color.content.secondary),
              ),
            ),
            SizedBox(height: t.spacing.md),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: AppTextField(
                key: const ValueKey('settings-search'),
                label: 'Search settings',
                hint: 'For example "GST", "printer", "logo"',
                controller: _search,
                prefix: const Icon(Icons.search),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SizedBox(height: t.spacing.md),
            if (total == 0)
              const EmptyState(
                icon: Icons.settings_outlined,
                title: 'No settings for your role',
                message: 'An admin or manager changes these. Ask them if something needs to change.',
              )
            else if (cards.isEmpty)
              EmptyState(
                icon: Icons.search_off,
                title: 'No setting called "${query.trim()}"',
                message: 'Try another word, like "tax", "printer" or "logo".',
                actionLabel: 'Clear search',
                onAction: () => setState(_search.clear),
              )
            else
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: _CardGrid(columns: columns, children: [
                  for (final (area, rows) in cards) _AreaCard(area: area, rows: rows, lockedIds: nav.lockedIds),
                ]),
              ),
          ],
        );
      },
    );
  }
}

/// Cards in [columns] columns; each row of cards is as tall as its tallest.
class _CardGrid extends StatelessWidget {
  const _CardGrid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.spacing.md;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final slice = children.sublist(i, (i + columns).clamp(0, children.length));
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var j = 0; j < columns; j++) ...[
              if (j > 0) SizedBox(width: gap),
              Expanded(child: j < slice.length ? slice[j] : const SizedBox.shrink()),
            ],
          ],
        ),
      ));
      if (i + columns < children.length) rows.add(SizedBox(height: gap));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.area, required this.rows, required this.lockedIds});

  final SettingsArea area;
  final List<NavItem> rows;
  final Set<String> lockedIds;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final pos = context.pos;
    final text = Theme.of(context).textTheme;
    return Container(
      key: ValueKey('settings-card-${area.id}'),
      decoration: BoxDecoration(
        color: pos.card,
        borderRadius: BorderRadius.circular(t.radius.lg),
        border: Border.all(color: pos.cardBorder, width: t.borderWidth.hairline),
        boxShadow: ext.cardShadow,
      ),
      padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.md, t.spacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: NavTokens.navTarget - t.spacing.sm,
                height: NavTokens.navTarget - t.spacing.sm,
                decoration: BoxDecoration(
                  color: ext.accentSubtle,
                  borderRadius: BorderRadius.circular(t.radius.md),
                ),
                child: Icon(area.icon, color: t.color.border.accent),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(area.label, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          for (var i = 0; i < rows.length; i++) ...[
            Divider(height: t.borderWidth.hairline, thickness: t.borderWidth.hairline, color: t.color.border.standard),
            _SettingRow(item: rows[i], locked: lockedIds.contains(rows[i].id)),
          ],
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.item, required this.locked});

  final NavItem item;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      key: ValueKey('setting-${item.id}'),
      borderRadius: BorderRadius.circular(t.radius.sm),
      onTap: () => context.go(item.route),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NavTokens.navTarget + 4),
        child: Row(
          children: [
            Icon(item.icon, size: 20, color: t.color.content.secondary),
            SizedBox(width: t.spacing.md),
            Expanded(child: Text(item.label, style: Theme.of(context).textTheme.bodyLarge)),
            if (locked) NavUpgradeChip(itemId: item.id),
            Icon(Icons.chevron_right, color: t.color.content.muted),
          ],
        ),
      ),
    );
  }
}
