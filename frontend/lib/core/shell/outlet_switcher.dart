import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/ho/data/ho_models.dart';
import '../../features/ho/data/ho_providers.dart';
import '../../features/ho/presentation/mo_l10n.dart';
import '../auth/permission_keys.dart';
import '../auth/permissions.dart';
import '../auth/session.dart';
import '../auth/session_controller.dart';
import '../ui/ui.dart';

/// Value of the "All outlets" menu item.
const _headOfficeValue = '__head_office__';

/// The header's outlet switcher: the person's outlets (with a live line when
/// head office data is available) and, for `ho.view`, "All outlets", which
/// opens `/ho` without leaving the current server-side outlet (PLAN 2.7).
/// [headOfficeActive] is true while `/ho` is showing.
class OutletSwitcher extends ConsumerWidget {
  const OutletSwitcher({
    super.key,
    required this.session,
    required this.narrow,
    this.headOfficeActive = false,
  });

  final Session? session;
  final bool narrow;
  final bool headOfficeActive;

  Future<void> _switchOutlet(BuildContext context, WidgetRef ref, String outletId) async {
    final l = context.moL10n;
    final ok = await ref.read(sessionProvider.notifier).switchOutlet(outletId);
    if (!context.mounted) return;
    if (ok) {
      final home = ref.read(sessionProvider).session?.persona.homeRoute ?? '/dashboard';
      context.go(home);
      showAppToast(context, l.mo_switch_done);
    } else {
      showAppToast(context, ref.read(sessionProvider).error ?? l.mo_switch_failed);
    }
  }

  void _enterHeadOffice(BuildContext context, WidgetRef ref) {
    ref.read(sessionProvider.notifier).enterHeadOffice();
    context.go('/ho');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final ext = context.ext;
    final l = context.moL10n;
    final s = session;
    final canHo = canOf(s, Perm.hoView);
    // Live lines come from /ho/outlets; without them the menu is just names.
    final live = canHo
        ? {
            for (final o in ref.watch(hoOutletsProvider).valueOrNull ?? const <HoOutletLive>[])
              o.id: moLiveLine(l, o.dayStatus, o.occupiedTables),
          }
        : const <String, String>{};

    // On a phone the name gives way first, so the page title and the header
    // icons always fit: 110 px from 360 px wide, less on smaller screens.
    final labelWidth = narrow ? (MediaQuery.sizeOf(context).width - 250).clamp(56.0, 110.0) : 160.0;

    return PopupMenuButton<String>(
      key: const ValueKey('mo-switcher'),
      tooltip: l.mo_switch_tooltip,
      onSelected: (id) {
        if (id == _headOfficeValue) {
          _enterHeadOffice(context, ref);
        } else {
          _switchOutlet(context, ref, id);
        }
      },
      itemBuilder: (_) => [
        if (canHo)
          PopupMenuItem<String>(
            key: const ValueKey('mo-switcher-ho'),
            value: _headOfficeValue,
            child: Row(
              children: [
                Icon(headOfficeActive ? Icons.check : Icons.domain_outlined, size: 18),
                SizedBox(width: t.spacing.sm),
                Text(l.mo_switch_all_outlets),
              ],
            ),
          ),
        for (final o in s?.outlets ?? const <OutletAccess>[])
          PopupMenuItem<String>(
            key: ValueKey('mo-switcher-${o.id}'),
            value: o.id,
            child: Row(
              children: [
                Icon(
                  !headOfficeActive && o.id == s?.outlet.id ? Icons.check : Icons.storefront_outlined,
                  size: 18,
                ),
                SizedBox(width: t.spacing.sm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${o.name} (${o.persona.name})'),
                      if (live[o.id] != null)
                        Text(
                          live[o.id]!,
                          style: TextStyle(fontSize: 12, color: t.color.content.secondary),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: ext.statusGreen, shape: BoxShape.circle),
            ),
            SizedBox(width: t.spacing.xs),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: labelWidth),
              child: Text(
                key: const ValueKey('mo-switcher-label'),
                headOfficeActive ? l.mo_switch_all_outlets : (s?.outlet.name ?? l.mo_switch_outlet),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}
