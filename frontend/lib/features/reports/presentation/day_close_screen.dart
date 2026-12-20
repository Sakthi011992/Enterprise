import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../accounting/presentation/day_close_tab.dart';
import '../../accounting/presentation/x_report_dialog.dart';

/// Money > Day close: count the drawer by note, takings by tender, short or
/// over with an icon, then close the day and share the Z-report. The X-report
/// (mid-shift) sits in the header.
class DayCloseScreen extends ConsumerWidget {
  const DayCloseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canX = can(ref, Perm.reportsView, AccessLevel.view);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Day close',
            actions: [
              if (canX)
                AppButton(
                  key: const ValueKey('dc-xreport'),
                  label: 'X-report',
                  icon: Icons.print_outlined,
                  onPressed: () => showXReportDialog(context),
                ),
            ],
          ),
          const Expanded(child: DayCloseTab()),
        ],
      ),
    );
  }
}
