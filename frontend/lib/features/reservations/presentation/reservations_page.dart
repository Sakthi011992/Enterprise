import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import 'reservation_l10n.dart';
import 'reservations_tab.dart';

/// `/reservations`: a shell page that shows the Reservations tab on its own.
/// The Customers & bookings screen (`/customers`) embeds the same
/// [ReservationsTab]; the planner may redirect this route there later.
class ReservationsPage extends StatelessWidget {
  const ReservationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.resL10n;
    return Scaffold(
      key: const ValueKey('reservations-page'),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(title: l.res_page_title, breadcrumb: l.res_page_breadcrumb),
            const Expanded(child: ReservationsTab()),
          ],
        ),
      ),
    );
  }
}
