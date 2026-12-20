import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/session.dart';
import '../auth/session_controller.dart';
import '../entitlements/subscription_banner.dart' show NavUpgradeChip;
import '../theme/glass.dart';
import '../theme/nav_tokens.dart';
import '../theme/theme_providers.dart';
import '../ui/ui.dart';
import '../ui/ui_style.dart';
import '../../features/guest_requests/presentation/guest_orders_badge.dart';
import 'nav_registry.dart';
import 'nav_sections.dart';

/// Phone bottom bar: four sections picked per persona, plus More, which opens
/// every section, Settings and the account actions.
class MobileNavBar extends ConsumerWidget {
  const MobileNavBar({
    super.key,
    required this.entries,
    required this.visible,
    required this.location,
    required this.session,
    this.lockedIds = const {},
  });

  /// Sections the user can see (from `visibleSections`).
  final List<SectionEntry> entries;

  /// Every page the user can see, for the search in More.
  final List<NavItem> visible;
  final String location;
  final Session? session;
  final Set<String> lockedIds;

  void _openMore(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MoreSheet(
        entries: entries,
        pages: visible,
        location: location,
        lockedIds: lockedIds,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final ext = context.ext;
    final tabs = bottomBarEntries(session, entries);
    final last = ref.watch(lastSectionRouteProvider);
    final currentSection = sectionIdForPath(location);

    final onTab = tabs.indexWhere((e) => e.section.id == currentSection);
    final selected = onTab == -1 ? tabs.length : onTab;
    final accent = t.color.border.accent;
    final muted = t.color.content.muted;

    return GlassBlur(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.color.background.header,
          border: Border(top: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
        ),
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            height: 68,
            indicatorColor: ext.accentSubtle,
            indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius.pill)),
            iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? accent : muted),
            ),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => kitTextStyle(t, t.typography.caption, s.contains(WidgetState.selected) ? t.color.content.primary : muted)
                  .copyWith(fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          child: NavigationBar(
            selectedIndex: selected,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (i) {
              if (i < tabs.length) {
                final e = tabs[i];
                context.go(sectionLandingRoute(e, lastRoute: last[e.section.id], lockedIds: lockedIds));
              } else {
                _openMore(context);
              }
            },
            destinations: [
              for (final e in tabs)
                NavigationDestination(
                  key: ValueKey('bottom-${e.section.id}'),
                  // Sell carries the live QR orders count, selected or not.
                  icon: e.pages.any((p) => p.id == guestOrdersNavId)
                      ? GuestOrdersTabIcon(icon: e.section.icon)
                      : Icon(e.section.icon),
                  selectedIcon: e.pages.any((p) => p.id == guestOrdersNavId)
                      ? GuestOrdersTabIcon(icon: e.section.selectedIcon)
                      : Icon(e.section.selectedIcon),
                  label: e.section.shortLabel,
                  tooltip: e.section.label,
                ),
              const NavigationDestination(
                key: ValueKey('bottom-more'),
                icon: Icon(Icons.apps),
                label: 'More',
                tooltip: 'All sections and settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every section and Settings, a page search, plus language, dark mode and
/// sign out.
class _MoreSheet extends ConsumerStatefulWidget {
  const _MoreSheet({required this.entries, required this.pages, required this.location, required this.lockedIds});

  final List<SectionEntry> entries;
  final List<NavItem> pages;
  final String location;
  final Set<String> lockedIds;

  @override
  ConsumerState<_MoreSheet> createState() => _MoreSheetState();
}

class _MoreSheetState extends ConsumerState<_MoreSheet> {
  String _query = '';

  Future<void> _signOut() async {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    await ref.read(sessionProvider.notifier).logout();
    router.go('/login');
  }

  void _go(String route) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.go(route);
  }

  Widget _row({
    required Key key,
    required IconData icon,
    required String label,
    String? detail,
    required bool on,
    bool locked = false,
    required VoidCallback onTap,
  }) {
    final t = context.tokens;
    final ext = context.ext;
    final text = Theme.of(context).textTheme;
    return Material(
      key: key,
      color: on ? ext.accentSubtle : Colors.transparent,
      borderRadius: BorderRadius.circular(t.radius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radius.md),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: NavTokens.navTarget + 8),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
            child: Row(
              children: [
                Icon(locked ? Icons.lock_outline : icon,
                    size: 22, color: on ? t.color.border.accent : t.color.content.secondary),
                SizedBox(width: t.spacing.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: text.bodyLarge?.copyWith(
                            color: on ? t.color.border.accent : null,
                            fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                          )),
                      if (detail != null)
                        Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
                    ],
                  ),
                ),
                if (locked) NavUpgradeChip(itemId: label) else Icon(Icons.chevron_right, color: t.color.content.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final text = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider).session;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final last = ref.watch(lastSectionRouteProvider);
    final name = session?.user.label ?? '';
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();
    final currentSection = sectionIdForPath(widget.location);

    final q = _query.trim().toLowerCase();
    final rows = <Widget>[];
    if (q.isEmpty) {
      for (final e in widget.entries) {
        rows.add(_row(
          key: ValueKey('more-section-${e.section.id}'),
          icon: e.section.icon,
          label: e.section.label,
          detail: e.section.id == settingsSectionId ? null : [for (final p in e.pages) p.tabLabel].join(' · '),
          on: e.section.id == currentSection,
          locked: e.locked,
          onTap: () => _go(sectionLandingRoute(e, lastRoute: last[e.section.id], lockedIds: widget.lockedIds)),
        ));
      }
    } else {
      for (final p in widget.pages) {
        if (!(p.label.toLowerCase().contains(q) || p.keywords.contains(q))) continue;
        rows.add(_row(
          key: ValueKey('more-page-${p.id}'),
          icon: p.icon,
          label: p.label,
          detail: sectionById(p.section)?.label,
          on: isOnRoute(widget.location, p.route),
          onTap: () => _go(p.route),
        ));
      }
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: ext.accentSubtle,
                  foregroundColor: t.color.border.accent,
                  child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: text.titleSmall, overflow: TextOverflow.ellipsis),
                      Text(
                        '${session?.persona.name ?? ''} · ${session?.outlet.name ?? ''}',
                        style: text.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
            child: Row(
              children: [
                Expanded(
                  child: PopupMenuButton<String>(
                    tooltip: 'Language',
                    onSelected: (_) {},
                    itemBuilder: (_) => const [
                      PopupMenuItem<String>(value: 'en', child: Text('English')),
                      PopupMenuItem<String>(enabled: false, value: 'ta', child: Text('Tamil (coming soon)')),
                      PopupMenuItem<String>(enabled: false, value: 'hi', child: Text('Hindi (coming soon)')),
                    ],
                    child: const _QuickAction(icon: Icons.translate, label: 'English'),
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: _QuickAction(
                    icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    label: isDark ? 'Light mode' : 'Dark mode',
                    onTap: () => ref.read(themeModeProvider.notifier).toggle(),
                  ),
                ),
                SizedBox(width: t.spacing.sm),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.logout,
                    label: 'Sign out',
                    color: t.color.content.danger,
                    onTap: _signOut,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search ${widget.pages.length} pages',
                prefixIcon: const Icon(Icons.search, size: 20),
              ),
            ),
          ),
          Flexible(
            child: rows.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(t.spacing.lg),
                    child: Center(child: Text('No page matches "$_query".', style: text.bodySmall)),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(t.spacing.sm, t.spacing.sm, t.spacing.sm, t.spacing.md),
                    children: rows,
                  ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(
      {required this.icon, required this.label, this.onTap, this.color});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = color ?? t.color.content.secondary;
    return Material(
      color: t.color.background.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.md),
        side: BorderSide(color: t.color.border.standard),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radius.md)),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w500, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
