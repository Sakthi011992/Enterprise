import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/ai/presentation/ask_ai_panel.dart';
import '../../features/online/presentation/online_alert_banner.dart';
import '../../features/monitoring/presentation/support_session_strip.dart'; // phase 11 S-G
import '../auth/session.dart';
import '../auth/session_controller.dart';
import '../entitlements/subscription_banner.dart'; // phase 11 S-G
import '../theme/glass.dart';
import '../theme/nav_tokens.dart';
import '../theme/theme_providers.dart';
import '../ui/ui.dart';
import '../ui/ui_style.dart';
import 'command_palette.dart';
import 'mobile_nav.dart';
import 'nav_registry.dart';
import 'nav_sections.dart';
import 'notifications.dart';
import 'notifications_panel.dart';
import 'outlet_switcher.dart';
import 'section_nav.dart';

/// Shell around every signed-in page (navigation option C from
/// agents/designer/designs/navigation/HANDOFF.md):
///
/// * >= 768 px: section rail on the left, the section's pages as a full tab
///   row under the top bar.
/// * < 768 px: four sections in the bottom bar plus More, and the phone tab
///   rules ("3 + N more") under the top bar.
///
/// [location] is the matched path, used to pick the section, tab and density.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).session;
    // Keeps the unread-count poll alive while the shell is mounted.
    ref.watch(notificationsProvider);
    // phase 11 S-G: plan and outlet entitlements hide or lock nav items.
    final navView = ref.watch(entitledNavProvider);
    final visible = navView.items;
    final entries = visibleSections(visible, lockedIds: navView.lockedIds);
    final sectionId = sectionIdForPath(location);
    SectionEntry? current;
    for (final e in entries) {
      if (e.section.id == sectionId) current = e;
    }
    _rememberLastPage(ref, sectionId);
    final density =
        location.startsWith('/pos') ? AppDensity.pos : AppDensity.comfortable;

    return DensityScope(
      density: density,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              showCommandPalette(context, visible),
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
              showCommandPalette(context, visible),
          for (var i = 0; i < entries.length && i < 9; i++)
            SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), alt: true): () => context.go(
                  sectionLandingRoute(entries[i],
                      lastRoute: ref.read(lastSectionRouteProvider)[entries[i].section.id],
                      lockedIds: navView.lockedIds),
                ),
        },
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < NavTokens.railBreakpoint;
              final t = context.tokens;
              final aiOpen = ref.watch(askAiOpenProvider);

              return Scaffold(
                backgroundColor: t.color.background.canvas,
                bottomNavigationBar: narrow
                    ? MobileNavBar(
                        entries: entries,
                        visible: visible,
                        location: location,
                        session: session,
                        lockedIds: navView.lockedIds,
                      )
                    : null,
                body: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!narrow)
                      SectionRail(
                        entries: entries,
                        currentSectionId: sectionId,
                        lockedIds: navView.lockedIds,
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          if (narrow)
                            AnnotatedRegion<SystemUiOverlayStyle>(
                              // Light clock and icons on a dark header, dark ones on a light header.
                              value: ThemeData.estimateBrightnessForColor(
                                          t.color.background.header) ==
                                      Brightness.dark
                                  ? SystemUiOverlayStyle.light
                                  : SystemUiOverlayStyle.dark,
                              child: ColoredBox(
                                color: t.color.background.header,
                                child: SizedBox(
                                  width: double.infinity,
                                  height: MediaQuery.paddingOf(context).top,
                                ),
                              ),
                            ),
                          AppTopBar(
                            session: session,
                            narrow: narrow,
                            visible: visible,
                            location: location,
                            section: current?.section ?? sectionById(sectionId ?? ''),
                          ),
                          if (current != null && current.section.id != settingsSectionId)
                            SectionTabs(
                              key: ValueKey('tabs-${current.section.id}'),
                              entry: current,
                              location: location,
                              narrow: narrow,
                            ),
                          // phase 11 S-G: subscription status and live support session.
                          const SubscriptionBanner(),
                          const SupportSessionStrip(),
                          // phase 10 N-F: new online orders ring on every screen.
                          const OnlineAlertBanner(),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: current?.section.id == settingsSectionId && location != settingsHomeRoute
                                      ? SettingsPageFrame(location: location, visible: visible, child: child)
                                      : child,
                                ),
                                // Ask AI sits beside the page, never on the full AI page itself.
                                if (!narrow && aiOpen && !location.startsWith('/ai')) const AskAiSidePanel(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Remembers [location] as the last page used in its section, so a tap on
  /// the section brings the user back to it.
  void _rememberLastPage(WidgetRef ref, String? sectionId) {
    if (sectionId == null || sectionId == settingsSectionId) return;
    final last = ref.read(lastSectionRouteProvider);
    if (last[sectionId] == location) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lastSectionRouteProvider.notifier).state = {...ref.read(lastSectionRouteProvider), sectionId: location};
    });
  }
}

/// The shell's top bar: page title, search, outlet switcher, Ask AI, notifications
/// and the account menu. Public so its phone layout can be tested on its own.
class AppTopBar extends ConsumerWidget {
  const AppTopBar({
    super.key,
    required this.session,
    required this.narrow,
    required this.visible,
    required this.location,
    required this.section,
  });

  final String location;
  final Session? session;
  final bool narrow;
  final List<NavItem> visible;
  final NavSection? section;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(sessionProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final ext = context.ext;
    final s = session;
    final unread = ref.watch(notificationsProvider).unreadCount;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final name = s?.user.label ?? '';
    final initial = name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();

    final header = t.color.background.header;
    final onHeader = t.color.content.onHeader;
    final plainHeader = header == t.color.background.surface;
    final item = navItemForPath(location);
    final ai = visible.where((i) => i.section == assistantSectionId).firstOrNull;
    final titleStyle = kitTextStyle(t, t.typography.title, onHeader, display: true);

    // Title: the section name; on a settings page "Settings › page" with a
    // tappable crumb back to Settings home. Phones have no room for both names
    // (the page shows its own heading), so they get a back arrow instead.
    final Widget title;
    final onSettingsPage = section?.id == settingsSectionId && item != null && location != settingsHomeRoute;
    if (onSettingsPage && narrow) {
      title = LayoutBuilder(
        builder: (context, box) => Tooltip(
          message: 'Back to Settings',
          child: InkWell(
            key: const ValueKey('crumb-settings'),
            borderRadius: BorderRadius.circular(t.radius.sm),
            onTap: () => context.go(settingsHomeRoute),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: NavTokens.navTarget, minHeight: NavTokens.navTarget),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.arrow_back),
                  if (box.maxWidth >= NavTokens.topBarCrumbMinWidth) ...[
                    SizedBox(width: t.spacing.xs),
                    Flexible(child: Text('Settings', overflow: TextOverflow.ellipsis, style: titleStyle)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    } else if (onSettingsPage) {
      title = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const ValueKey('crumb-settings'),
            borderRadius: BorderRadius.circular(t.radius.sm),
            onTap: () => context.go(settingsHomeRoute),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.xs, vertical: t.spacing.xs),
              child: Text('Settings', style: titleStyle.copyWith(color: onHeader.withValues(alpha: 0.7))),
            ),
          ),
          Icon(Icons.chevron_right, size: 20, color: onHeader.withValues(alpha: 0.7)),
          Flexible(child: Text(item.label, overflow: TextOverflow.ellipsis, style: titleStyle)),
        ],
      );
    } else {
      title = Text(
        (narrow ? section?.shortLabel : section?.label) ?? item?.label ?? s?.tenant.name ?? 'POS Billing',
        overflow: TextOverflow.ellipsis,
        style: titleStyle,
      );
    }

    final account = PopupMenuButton<String>(
      key: const ValueKey('account-menu'),
      tooltip: 'Account',
      onSelected: (v) {
        if (v == 'signout') _signOut(context, ref);
        if (v == 'theme') ref.read(themeModeProvider.notifier).toggle();
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s?.user.label ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${s?.persona.name ?? ''} · ${s?.outlet.name ?? ''}'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'theme',
          child: Row(children: [
            Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 18),
            SizedBox(width: t.spacing.sm),
            Text(isDark ? 'Light mode' : 'Dark mode'),
          ]),
        ),
        const PopupMenuItem<String>(
          enabled: false,
          child: Row(children: [
            Icon(Icons.translate, size: 18),
            SizedBox(width: 8),
            Text('English · Tamil, Hindi soon'),
          ]),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'signout',
          child: Row(children: [Icon(Icons.logout, size: 18), SizedBox(width: 8), Text('Sign out')]),
        ),
      ],
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.xs),
        child: CircleAvatar(
          radius: 18,
          backgroundColor: ext.neutralSubtle,
          foregroundColor: ext.onNeutralSubtle,
          child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ),
    );

    return GlassBlur(
      child: Container(
        height: NavTokens.topBar,
        padding: EdgeInsets.symmetric(horizontal: narrow ? t.spacing.sm : t.spacing.md),
        decoration: BoxDecoration(
          color: header,
          border: Border(
            bottom: BorderSide(color: plainHeader ? t.color.border.standard : header, width: t.borderWidth.hairline),
          ),
        ),
        child: IconButtonTheme(
          data: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: onHeader)),
          child: IconTheme.merge(
            data: IconThemeData(color: onHeader),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: onHeader),
              child: Row(
                children: [
                  Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: title)),
                  if (narrow) ...[
                    if (MediaQuery.sizeOf(context).width >= NavTokens.topBarSearchBreakpoint)
                      AppIconButton(
                        icon: Icons.search,
                        tooltip: 'Search pages',
                        onPressed: () => showCommandPalette(context, visible),
                      ),
                  ] else ...[
                    // A fixed share of the bar, so the title keeps the rest and
                    // nothing is left empty after the avatar.
                    SizedBox(
                      width: (MediaQuery.sizeOf(context).width * 0.28).clamp(160.0, 360.0),
                      child: _SearchField(onTap: () => showCommandPalette(context, visible)),
                    ),
                    SizedBox(width: t.spacing.sm),
                  ],
                  OutletSwitcher(
                    session: s,
                    narrow: narrow,
                    headOfficeActive: location == '/ho' || location.startsWith('/ho/'),
                  ),
                  if (ai != null)
                    IconButton(
                      key: const ValueKey('topbar-ai'),
                      tooltip: ai.label,
                      isSelected: isOnRoute(location, ai.route) || ref.watch(askAiOpenProvider),
                      icon: Icon(Icons.auto_awesome_outlined, color: t.color.border.accent),
                      selectedIcon: Icon(Icons.auto_awesome, color: t.color.border.accent),
                      onPressed: () => openAskAi(context, ref, narrow: narrow),
                    ),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppIconButton(
                        icon: Icons.notifications_none,
                        tooltip: 'Notifications',
                        badgeCount: unread == 0 ? null : unread,
                        onPressed: () => showNotificationsPanel(context),
                      ),
                      if (unread > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: IgnorePointer(
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: ext.statusRed,
                                shape: BoxShape.circle,
                                border: Border.all(color: header, width: 1.5),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  account,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Search or jump to… Ctrl K" button in the top bar.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final header = t.color.background.header;
    final onHeader = t.color.content.onHeader;
    // On a coloured header the box is a translucent tint of it instead of a light field.
    final plain = header == t.color.background.surface;
    final fill =
        plain ? context.ext.subtleFill : Color.lerp(header, onHeader, 0.08)!;
    final line =
        plain ? t.color.border.standard : Color.lerp(header, onHeader, 0.18)!;
    final hint =
        plain ? t.color.content.muted : onHeader.withValues(alpha: 0.75);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: InkWell(
        borderRadius: BorderRadius.circular(t.radius.md),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(t.radius.md),
            border: Border.all(color: line),
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 18, color: hint),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: Text(
                  'Search or jump to…',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: hint),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: plain ? t.color.background.surface : fill,
                  borderRadius: BorderRadius.circular(t.radius.sm),
                  border: Border.all(color: line),
                ),
                child: Text(
                  'Ctrl K',
                  style: TextStyle(
                      color: plain ? t.color.content.secondary : hint,
                      fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A settings page with the other pages of its area listed on the left, on
/// wide screens. Phones keep the page alone; the top bar's "Settings ›" crumb
/// goes back.
class SettingsPageFrame extends StatelessWidget {
  const SettingsPageFrame({super.key, required this.location, required this.visible, required this.child});

  final String location;
  final List<NavItem> visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final item = navItemForPath(location);
    final area = item == null ? null : settingsAreas.where((a) => a.pageIds.contains(item.id)).firstOrNull;
    if (area == null) return child;
    final byId = {for (final i in visible) i.id: i};
    final pages = [for (final id in area.pageIds) if (byId[id] != null) byId[id]!];
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < NavTokens.settingsSideBreakpoint || pages.length < 2) return child;
      final t = context.tokens;
      final ext = context.ext;
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: NavTokens.settingsSideWidth,
          child: ListView(
            key: const ValueKey('settings-side'),
            padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.md, t.spacing.sm, t.spacing.md),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.sm, 0, t.spacing.sm, t.spacing.sm),
                child: Row(children: [
                  Icon(area.icon, size: t.typography.title.size, color: t.color.content.muted),
                  SizedBox(width: t.spacing.sm),
                  Expanded(
                    child: Text(area.label,
                        style: TextStyle(
                            color: t.color.content.muted,
                            fontSize: t.typography.label.size,
                            fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
              for (final p in pages)
                Padding(
                  padding: EdgeInsets.only(bottom: t.spacing.xs),
                  child: Material(
                    color: isOnRoute(location, p.route) ? ext.accentSubtle : Colors.transparent,
                    borderRadius: BorderRadius.circular(t.radius.md),
                    child: InkWell(
                      key: ValueKey('settings-side-${p.id}'),
                      borderRadius: BorderRadius.circular(t.radius.md),
                      onTap: () => context.go(p.route),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: t.spacing.sm + t.spacing.xs),
                        child: Row(children: [
                          Icon(p.icon,
                              size: t.typography.title.size,
                              color: isOnRoute(location, p.route) ? ext.onAccentSubtle : t.color.content.secondary),
                          SizedBox(width: t.spacing.sm),
                          Expanded(
                            child: Text(p.label,
                                style: TextStyle(
                                  fontSize: t.typography.label.size,
                                  fontWeight: isOnRoute(location, p.route) ? FontWeight.w700 : FontWeight.w500,
                                  color: isOnRoute(location, p.route) ? ext.onAccentSubtle : t.color.content.primary,
                                )),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: child),
      ]);
    });
  }
}
