import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../supply/data/outlet_directory.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_providers.dart';
import 'account_tab.dart';
import 'statements_tab.dart';

/// `/franchise`: Franchise. Royalty statements (preview, create, issue,
/// receipts, PDF) and the statement of account. A franchise session sees its
/// own outlet only and cannot write.
class FranchiseScreen extends ConsumerStatefulWidget {
  const FranchiseScreen({super.key, this.initialTab});

  final FranchiseTab? initialTab;

  /// Reads `?tab=statements|account`.
  static FranchiseTab? tabFromQuery(String? value) => switch (value) {
        'statements' => FranchiseTab.statements,
        'account' => FranchiseTab.account,
        _ => null,
      };

  @override
  ConsumerState<FranchiseScreen> createState() => _FranchiseScreenState();
}

class _FranchiseScreenState extends ConsumerState<FranchiseScreen> {
  FranchiseTab? _picked;

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    if (!can(ref, Perm.franchiseManage, AccessLevel.view)) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.sup_fr_no_access)));
    }
    final franchiseSession = ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
    final canEdit = can(ref, Perm.franchiseManage, AccessLevel.edit) && !franchiseSession;
    final tab = _picked ?? widget.initialTab ?? FranchiseTab.statements;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l.sup_fr_title,
              breadcrumb: l.sup_fr_breadcrumb,
              actions: [
                if (canEdit)
                  AppButton(
                    key: const ValueKey('fr-new-statement'),
                    label: l.sup_fr_new_statement,
                    icon: Icons.add,
                    variant: AppButtonVariant.primary,
                    onPressed: () => startNewStatement(context, ref),
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
              child: SupTabBar<FranchiseTab>(
                keyPrefix: 'fr-tabbar',
                tabs: [
                  (FranchiseTab.statements, l.sup_fr_tab_statements),
                  (FranchiseTab.account, l.sup_fr_tab_account),
                ],
                selected: tab,
                onSelect: (x) => setState(() => _picked = x),
              ),
            ),
            Expanded(
              child: switch (tab) {
                FranchiseTab.statements => const StatementsTab(),
                FranchiseTab.account => const AccountTab(),
              },
            ),
          ],
        ),
      ),
    );
  }
}
