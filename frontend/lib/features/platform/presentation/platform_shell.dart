import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../data/platform_models.dart';
import '../data/platform_providers.dart';
import 'platform_l10n.dart';
import 'platform_signin_screen.dart' show kPltInk, kPltInkMuted, kPltInkRaised, kPltInkText;

/// The four tabs of the console, in order.
class PltTab {
  const PltTab(this.id, this.path);

  final String id;
  final String path;
}

const pltTabs = [
  PltTab('tenants', '/platform/tenants'),
  PltTab('plans', '/platform/plans'),
  PltTab('revenue', '/platform/revenue'),
  PltTab('support', '/platform/support'),
];

/// Index of the tab that owns [location] (the support session page belongs to Support).
int pltTabIndex(String location) {
  for (var i = 0; i < pltTabs.length; i++) {
    if (location == pltTabs[i].path || location.startsWith('${pltTabs[i].path}/')) return i;
  }
  return 0;
}

/// Dark top bar with the tabs Tenants, Plans & features, Usage & revenue and Support, around the page. Outside
/// the venue shell: no outlet switcher, no venue navigation.
class PlatformShell extends ConsumerWidget {
  const PlatformShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  String _label(AppLocalizations l, String id) {
    switch (id) {
      case 'plans':
        return l.plt_tab_plans;
      case 'revenue':
        return l.plt_tab_revenue;
      case 'support':
        return l.plt_tab_support;
    }
    return l.plt_tab_tenants;
  }

  String _role(AppLocalizations l, PlatformUser user) =>
      user.isSuperAdmin ? l.plt_role_super_admin : l.plt_role_support;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.pltL10n;
    final t = context.tokens;
    final state = ref.watch(platformSessionProvider);
    final user = state.user;
    if (user == null) {
      // Restoring the stored session, or about to be sent to the sign-in page.
      return const Scaffold(body: PltShellLoading());
    }
    final selected = pltTabIndex(location);
    return Scaffold(
      backgroundColor: t.color.background.surface,
      body: Column(
        children: [
          _topBar(context, ref, l, t, user, selected),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context, WidgetRef ref, AppLocalizations l, ThemeTokens t, PlatformUser user, int selected) {
    return Material(
      color: kPltInk,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  l.plt_console_title,
                  style: const TextStyle(color: kPltInkText, fontWeight: FontWeight.w700),
                ),
              ),
              for (var i = 0; i < pltTabs.length; i++)
                _TabLink(
                  key: ValueKey('plt-tab-${pltTabs[i].id}'),
                  label: _label(l, pltTabs[i].id),
                  selected: i == selected,
                  onTap: () => context.go(pltTabs[i].path),
                ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  '${user.label} · ${_role(l, user)}',
                  key: const ValueKey('plt-user-label'),
                  style: const TextStyle(color: kPltInkMuted, fontSize: 13),
                ),
              ),
              TextButton(
                key: const ValueKey('plt-signout'),
                style: TextButton.styleFrom(foregroundColor: kPltInkText),
                onPressed: () => ref.read(platformSessionProvider.notifier).signOut(),
                child: Text(l.plt_sign_out),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabLink extends StatelessWidget {
  const _TabLink({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? kPltInkRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: selected ? kPltInkText : const Color(0xFFD4D4D8),
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

/// A plain spinner page.
class PltShellLoading extends StatelessWidget {
  const PltShellLoading({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator());
}
