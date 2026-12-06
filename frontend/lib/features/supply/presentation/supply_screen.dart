import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../data/outlet_directory.dart';
import '../data/supply_providers.dart';
import 'board_tab.dart';
import 'incoming_tab.dart';
import 'production_tab.dart';
import 'requests_tab.dart';
import 'supply_l10n.dart';
import 'supply_widgets.dart';

/// `/supply`: Supply. Requests (what this outlet asked for), Incoming (what
/// others asked of it), the dispatch board and production. A central kitchen
/// opens on Incoming.
class SupplyScreen extends ConsumerStatefulWidget {
  const SupplyScreen({super.key, this.initialTab});

  /// Tab to open first (`/supply?tab=board`). Falls back to the default.
  final SupplyTab? initialTab;

  /// Reads `?tab=requests|incoming|board|production`.
  static SupplyTab? tabFromQuery(String? value) => switch (value) {
        'requests' => SupplyTab.requests,
        'incoming' => SupplyTab.incoming,
        'board' => SupplyTab.board,
        'production' => SupplyTab.production,
        _ => null,
      };

  @override
  ConsumerState<SupplyScreen> createState() => _SupplyScreenState();
}

class _SupplyScreenState extends ConsumerState<SupplyScreen> {
  SupplyTab? _picked;

  String _label(SupplyTab tab) {
    final l = context.supL10n;
    return switch (tab) {
      SupplyTab.requests => l.sup_tab_requests,
      SupplyTab.incoming => l.sup_tab_incoming,
      SupplyTab.board => l.sup_tab_board,
      SupplyTab.production => l.sup_tab_production,
    };
  }

  List<SupplyTab> _allowed() => [
        if (can(ref, Perm.supplyIndent, AccessLevel.view)) SupplyTab.requests,
        if (can(ref, Perm.supplyDispatch, AccessLevel.view)) SupplyTab.incoming,
        if (can(ref, Perm.supplyDispatch, AccessLevel.view)) SupplyTab.board,
        if (can(ref, Perm.supplyProduction, AccessLevel.view)) SupplyTab.production,
      ];

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final allowed = _allowed();
    if (allowed.isEmpty) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.sup_no_access)));
    }
    final isKitchen = ref.watch(currentSupOutletProvider).valueOrNull?.isCentralKitchen ?? false;
    final defaultTab = isKitchen && allowed.contains(SupplyTab.incoming) ? SupplyTab.incoming : allowed.first;
    final wanted = _picked ?? widget.initialTab;
    final tab = wanted != null && allowed.contains(wanted) ? wanted : defaultTab;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.sup_title, breadcrumb: l.sup_breadcrumb),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: SupTabBar<SupplyTab>(
                tabs: [for (final x in allowed) (x, _label(x))],
                selected: tab,
                onSelect: (x) => setState(() => _picked = x),
              ),
            ),
            Expanded(
              child: switch (tab) {
                SupplyTab.requests => const RequestsTab(),
                SupplyTab.incoming => const IncomingTab(),
                SupplyTab.board => const BoardTab(),
                SupplyTab.production => const ProductionTab(),
              },
            ),
          ],
        ),
      ),
    );
  }
}
