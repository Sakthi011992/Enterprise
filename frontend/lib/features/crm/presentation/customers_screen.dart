import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import 'crm_l10n.dart';
import 'customers_tab.dart';
import 'loyalty_tiers_tab.dart';

/// The tabs of `/customers`. The board's Events & tickets, Marketing
/// campaigns, Feedback and House accounts tabs are out of scope (PLAN D-14).
enum CrmTab { customers, reservations, tiers }

/// `/customers`: Customers | Reservations | Loyalty tiers in one screen
/// (board `Customers & bookings`).
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key, this.initialTab, this.csvPicker});

  /// Tab to open first (`/customers?tab=reservations` and the
  /// `/reservations` deep link). Falls back to the first tab the user may see.
  final CrmTab? initialTab;

  /// Test hook for the import dialog.
  final Future<String?> Function()? csvPicker;

  /// Reads `?tab=customers|reservations|tiers`.
  static CrmTab? tabFromQuery(String? value) => switch (value) {
        'customers' => CrmTab.customers,
        'reservations' => CrmTab.reservations,
        'tiers' => CrmTab.tiers,
        _ => null,
      };

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  CrmTab? _picked;

  List<CrmTab> _allowed(bool customers, bool reservations) => [
        if (customers) CrmTab.customers,
        if (reservations) CrmTab.reservations,
        if (customers) CrmTab.tiers,
      ];

  String _label(CrmTab tab) {
    final l = context.crmL10n;
    return switch (tab) {
      CrmTab.customers => l.crm_tab_customers,
      CrmTab.reservations => l.crm_tab_reservations,
      CrmTab.tiers => l.crm_tab_tiers,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.crmL10n;
    final canCustomers = can(ref, Perm.crmCustomers, AccessLevel.view);
    final canReservations = can(ref, Perm.reservations, AccessLevel.view);
    final allowed = _allowed(canCustomers, canReservations);
    if (allowed.isEmpty) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.crm_no_access)));
    }
    final wanted = _picked ?? widget.initialTab;
    final tab = wanted != null && allowed.contains(wanted) ? wanted : allowed.first;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.crm_title, breadcrumb: l.crm_breadcrumb),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: _TabBar(
                tabs: [for (final x in allowed) (x, _label(x))],
                selected: tab,
                onSelect: (x) => setState(() => _picked = x),
              ),
            ),
            Expanded(
              child: switch (tab) {
                CrmTab.customers => CustomersTab(csvPicker: widget.csvPicker),
                // TODO(planner): replace with ReservationsTab from R-E
                CrmTab.reservations => const _ReservationsPlaceholder(),
                CrmTab.tiers => const LoyaltyTiersTab(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tabs, required this.selected, required this.onSelect});

  final List<(CrmTab, String)> tabs;
  final CrmTab selected;
  final ValueChanged<CrmTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.color.border.standard, width: t.borderWidth.hairline)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (tab, label) in tabs)
              Semantics(
                button: true,
                selected: tab == selected,
                label: label,
                child: InkWell(
                  key: ValueKey('crm-tab-${tab.name}'),
                  onTap: () => onSelect(tab),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: tab == selected ? t.color.border.accent : Colors.transparent,
                          width: t.borderWidth.thick,
                        ),
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontWeight: tab == selected ? FontWeight.w600 : FontWeight.w500,
                          color: tab == selected ? t.color.content.primary : t.color.content.secondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Stands in for R-E's `ReservationsTab` until the two branches are merged.
class _ReservationsPlaceholder extends StatelessWidget {
  const _ReservationsPlaceholder();

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    return EmptyState(
      key: const ValueKey('crm-reservations-placeholder'),
      title: l.crm_reservations_placeholder_title,
      message: l.crm_reservations_placeholder_message,
      icon: Icons.event_seat_outlined,
    );
  }
}
