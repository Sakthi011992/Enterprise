import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/session_controller.dart';
import '../providers.dart';
import '../theme/glass.dart';
import '../theme/nav_tokens.dart';
import '../ui/ui.dart';
import '../ui/ui_style.dart';
import 'nav_registry.dart';
import 'nav_sections.dart';

/// Hint key for the one-time "took the 3rd tab" toast.
const tabSwapHintKey = 'phoneTabSwap';

/// The section rail on tablet and web: brand mark, the work sections, and
/// Settings pinned at the bottom. Replaces the old side nav and icon rail.
class SectionRail extends ConsumerWidget {
  const SectionRail({
    super.key,
    required this.entries,
    required this.currentSectionId,
    required this.lockedIds,
  });

  final List<SectionEntry> entries;
  final String? currentSectionId;
  final Set<String> lockedIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final header = t.color.background.header;
    final plainHeader = header == t.color.background.surface;
    final last = ref.watch(lastSectionRouteProvider);
    SectionEntry? settings;
    final work = <SectionEntry>[];
    for (final e in entries) {
      if (e.section.id == settingsSectionId) {
        settings = e;
      } else {
        work.add(e);
      }
    }

    Widget item(SectionEntry e) => _RailItem(
          entry: e,
          selected: e.section.id == currentSectionId,
          onTap: () => context.go(sectionLandingRoute(e, lastRoute: last[e.section.id], lockedIds: lockedIds)),
        );

    return GlassBlur(
      child: Container(
        width: NavTokens.navRail,
        decoration: BoxDecoration(
          color: header,
          border: Border(
            right: BorderSide(color: plainHeader ? t.color.border.standard : header, width: t.borderWidth.hairline),
          ),
        ),
        child: SafeArea(
          right: false,
          child: Column(
            children: [
              SizedBox(height: NavTokens.topBar, child: const Center(child: BrandMark())),
              SizedBox(height: t.spacing.sm),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                  children: [for (final e in work) item(e)],
                ),
              ),
              if (settings != null) ...[
                item(settings),
                SizedBox(height: t.spacing.sm),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Accent rounded square with the venue glyph.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: NavTokens.navIndicatorHeight + t.spacing.sm,
      height: NavTokens.navIndicatorHeight + t.spacing.sm,
      decoration: BoxDecoration(
        color: t.color.background.accent,
        borderRadius: BorderRadius.circular(t.radius.md),
      ),
      child: Icon(Icons.storefront, color: t.color.content.onAccent),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.entry, required this.selected, required this.onTap});

  final SectionEntry entry;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ext = context.ext;
    final onHeader = t.color.content.onHeader;
    final section = entry.section;
    final locked = entry.locked;
    final fg = locked ? onHeader.withValues(alpha: 0.55) : onHeader;
    final iconColor = selected ? t.color.border.accent : fg;
    final label = kitTextStyle(t, t.typography.caption, fg).copyWith(
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
    );

    return Tooltip(
      message: locked ? '${section.label} · Add-on' : section.label,
      waitDuration: const Duration(milliseconds: 400),
      child: Semantics(
        button: true,
        selected: selected,
        label: locked ? '${section.label}, add-on, not in your plan' : section.label,
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('rail-${section.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(t.radius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: NavTokens.navTarget + 16),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: NavTokens.navIndicatorWidth,
                    height: NavTokens.navIndicatorHeight,
                    decoration: BoxDecoration(
                      color: selected ? ext.accentSubtle : Colors.transparent,
                      borderRadius: BorderRadius.circular(t.radius.pill),
                    ),
                    child: Icon(
                      locked ? Icons.lock_outline : (selected ? section.selectedIcon : section.icon),
                      color: iconColor,
                    ),
                  ),
                  SizedBox(height: t.spacing.xs),
                  Text(
                    section.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: label,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The current section's pages as one row of tabs under the top bar.
///
/// * Tablet and web: every page, icon and label (scrolls only if a narrow
///   tablet overflows, the [AppSegmentedBar] rule).
/// * Phone: four pages or fewer all show; five or more show three tabs and an
///   "N more" tab that drops down the rest, with "Choose my 3 tabs" last.
/// * A section with a single page has no tab row.
class SectionTabs extends ConsumerStatefulWidget {
  const SectionTabs({
    super.key,
    required this.entry,
    required this.location,
    required this.narrow,
  });

  final SectionEntry entry;
  final String location;
  final bool narrow;

  @override
  ConsumerState<SectionTabs> createState() => _SectionTabsState();
}

class _SectionTabsState extends ConsumerState<SectionTabs> {
  final _barKey = GlobalKey();
  bool _menuOpen = false;

  NavItem? get _current {
    NavItem? best;
    for (final p in widget.entry.pages) {
      if (isOnRoute(widget.location, p.route) && (best == null || p.route.length > best.route.length)) best = p;
    }
    return best;
  }

  void _maybeShowSwapHint(PhoneTabs tabs) {
    final swapped = tabs.swapped;
    if (swapped == null) return;
    final store = ref.read(sessionStoreProvider);
    if (store.hasSeenHint(tabSwapHintKey)) return;
    store.markHintSeen(tabSwapHintKey);
    final current = tabs.tabs.last;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showAppToast(
        context,
        '${current.tabLabel} took the 3rd tab while you are here. '
        '${swapped.tabLabel} moved into "${tabs.hidden.length} more".',
      );
    });
  }

  Future<void> _openMore(PhoneTabs tabs) async {
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final t = context.tokens;
    final topLeft = box.localToGlobal(Offset(0, box.size.height + t.spacing.xs), ancestor: overlay);
    final right = overlay.size.width - (topLeft.dx + box.size.width);
    setState(() => _menuOpen = true);
    final picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        overlay.size.width - right - NavTokens.moreMenuWidth,
        topLeft.dy,
        right,
        0,
      ),
      constraints: const BoxConstraints(minWidth: NavTokens.moreMenuWidth, maxWidth: NavTokens.moreMenuWidth),
      // Solid, not glass, so the list reads over any page.
      color: context.pos.card,
      elevation: t.elevation.lg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radius.lg)),
      items: [
        PopupMenuItem<String>(
          enabled: false,
          height: NavTokens.navTarget - t.spacing.sm,
          child: Text(
            'MORE IN ${widget.entry.section.label.toUpperCase()}',
            style: kitTextStyle(t, t.typography.caption, t.color.content.muted)
                .copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.6),
          ),
        ),
        for (final p in tabs.hidden)
          PopupMenuItem<String>(
            key: ValueKey('more-${p.id}'),
            value: p.route,
            height: NavTokens.navTarget,
            child: Row(
              children: [
                Icon(p.icon, size: 20, color: t.color.content.secondary),
                SizedBox(width: t.spacing.md),
                Expanded(child: Text(p.label, style: kitTextStyle(t, t.typography.body, t.color.content.primary))),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          key: const ValueKey('more-choose'),
          value: '__choose',
          height: NavTokens.navTarget,
          child: Row(
            children: [
              Icon(Icons.tune, size: 20, color: t.color.border.accent),
              SizedBox(width: t.spacing.md),
              Text(
                'Choose my 3 tabs',
                style: kitTextStyle(t, t.typography.body, t.color.border.accent).copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    );
    if (!mounted) return;
    setState(() => _menuOpen = false);
    if (picked == null) return;
    if (picked == '__choose') {
      await _chooseTabs();
    } else {
      context.go(picked);
    }
  }

  Future<void> _chooseTabs() async {
    final session = ref.read(sessionProvider).session;
    final entry = widget.entry;
    final pins = ref.read(sectionTabPinsProvider)[entry.section.id] ?? const <String>[];
    final current = chosenTabs(
      sectionId: entry.section.id,
      pages: entry.pages,
      persona: session?.persona.key,
      pins: pins,
    );
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => ChooseTabsSheet(section: entry.section, pages: entry.pages, initial: [for (final p in current) p.id]),
    );
    if (result == null || !mounted) return;
    ref.read(sectionTabPinsProvider.notifier).setPins(entry.section.id, result);
    showAppToast(context, 'Your 3 tabs for ${entry.section.label} are saved.');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final entry = widget.entry;
    if (entry.pages.length <= 1) return const SizedBox.shrink();
    final current = _current;

    List<AppSegment> segmentsFor(List<NavItem> pages, {required bool short}) => [
          for (final p in pages)
            AppSegment(
              key: ValueKey('tab-${p.id}'),
              label: short ? p.tabLabel : p.label,
              icon: p.icon,
              selected: p == current,
              onTap: p == current ? () {} : () => context.go(p.route),
            ),
        ];

    final Widget bar;
    if (!widget.narrow) {
      // Natural-width tabs, left-aligned, so full labels show ("Menu &
      // products"); a narrow tablet that overflows scrolls the row.
      bar = AppSegmentedBar(
        maxWidth: double.infinity,
        minSegmentWidth: double.infinity,
        segments: segmentsFor(entry.pages, short: false),
      );
    } else {
      final session = ref.watch(sessionProvider).session;
      final pins = ref.watch(sectionTabPinsProvider)[entry.section.id] ?? const <String>[];
      final tabs = phoneTabs(
        sectionId: entry.section.id,
        pages: entry.pages,
        location: widget.location,
        persona: session?.persona.key,
        pins: pins,
      );
      _maybeShowSwapHint(tabs);
      bar = AppSegmentedBar(
        key: _barKey,
        maxWidth: double.infinity,
        minSegmentWidth: 0,
        compactBreakpoint: double.infinity,
        segments: [
          ...segmentsFor(tabs.tabs, short: true),
          if (tabs.hidden.isNotEmpty)
            AppSegment(
              key: const ValueKey('tab-more'),
              label: '${tabs.hidden.length} more',
              icon: _menuOpen ? Icons.expand_less : Icons.expand_more,
              selected: false,
              onTap: () => _openMore(tabs),
            ),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.narrow ? t.spacing.sm : t.spacing.md,
        t.spacing.sm,
        widget.narrow ? t.spacing.sm : t.spacing.md,
        0,
      ),
      child: bar,
    );
  }
}

/// "Choose my 3 tabs": pick up to three pages for the phone tab row.
class ChooseTabsSheet extends StatefulWidget {
  const ChooseTabsSheet({super.key, required this.section, required this.pages, required this.initial});

  final NavSection section;
  final List<NavItem> pages;
  final List<String> initial;

  @override
  State<ChooseTabsSheet> createState() => _ChooseTabsSheetState();
}

class _ChooseTabsSheetState extends State<ChooseTabsSheet> {
  late final List<String> _picked = [...widget.initial];

  void _toggle(String id) {
    setState(() {
      if (_picked.contains(id)) {
        _picked.remove(id);
      } else if (_picked.length < phoneTabSlots) {
        _picked.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final full = _picked.length >= phoneTabSlots;
    return Padding(
      padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choose my 3 tabs', style: kitTextStyle(t, t.typography.title, t.color.content.primary, display: true)),
          SizedBox(height: t.spacing.xs),
          Text(
            'These show first in ${widget.section.label} on your phone. The rest stay under "more".',
            style: kitTextStyle(t, t.typography.body, t.color.content.secondary),
          ),
          SizedBox(height: t.spacing.sm),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in widget.pages)
                  CheckboxListTile(
                    key: ValueKey('choose-${p.id}'),
                    value: _picked.contains(p.id),
                    onChanged: (!_picked.contains(p.id) && full) ? null : (_) => _toggle(p.id),
                    secondary: Icon(p.icon),
                    title: Text(p.label),
                    subtitle: _picked.contains(p.id) ? Text('Tab ${_picked.indexOf(p.id) + 1}') : null,
                    controlAffinity: ListTileControlAffinity.trailing,
                  ),
              ],
            ),
          ),
          SizedBox(height: t.spacing.sm),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Use defaults',
                  variant: AppButtonVariant.secondary,
                  onPressed: () => Navigator.of(context).pop(const <String>[]),
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: AppButton(
                  key: const ValueKey('choose-save'),
                  label: 'Save',
                  variant: AppButtonVariant.primary,
                  onPressed: _picked.length == phoneTabSlots ? () => Navigator.of(context).pop(_picked) : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
