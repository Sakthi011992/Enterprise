import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../supply/data/outlet_directory.dart';
import '../../supply/data/supply_models.dart';
import '../../supply/domain/supply_rules.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../data/franchise_providers.dart';
import 'new_statement_dialog.dart';
import 'statement_detail_dialog.dart';
import 'statement_widgets.dart';

/// Opens "New statement" and, when a draft was created, its detail so it can
/// be issued. Shared by the tab and the screen header.
Future<void> startNewStatement(BuildContext context, WidgetRef ref) async {
  final created = await showNewStatementDialog(context);
  if (created == null || !context.mounted) return;
  refreshFranchise(ref);
  showAppToast(context, context.supL10n.sup_fr_toast_draft(created.number));
  await showStatementDetail(context, created.id);
}

/// Franchise > Statements: royalty statements with outlet and status filters.
class StatementsTab extends ConsumerStatefulWidget {
  const StatementsTab({super.key});

  @override
  ConsumerState<StatementsTab> createState() => _StatementsTabState();
}

class _StatementsTabState extends ConsumerState<StatementsTab> {
  /// Empty string means all.
  String _outlet = '';
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final franchiseSession = ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
    final outlets = ref.watch(frOutletsProvider).valueOrNull ?? const <SupOutlet>[];
    final outlet = outlets.any((o) => o.id == _outlet) ? _outlet : '';
    final async = ref.watch(frStatementsProvider((outlet, _status)));
    return SupScroll(
      children: [
        Text(l.sup_fr_statements_hint, style: Theme.of(context).textTheme.bodySmall),
        SizedBox(height: t.spacing.sm),
        Wrap(
          spacing: t.spacing.md,
          runSpacing: t.spacing.sm,
          children: [
            if (!franchiseSession)
              SizedBox(
                width: 260,
                child: AppSelect<String>(
                  key: const ValueKey('fr-filter-outlet'),
                  label: l.sup_fr_outlet,
                  value: outlet,
                  items: [
                    AppSelectItem('', l.sup_fr_all_outlets),
                    for (final o in outlets) AppSelectItem(o.id, o.name),
                  ],
                  onChanged: (v) => setState(() => _outlet = v ?? ''),
                ),
              ),
            SizedBox(
              width: 220,
              child: AppSelect<String>(
                key: const ValueKey('fr-filter-status'),
                label: l.sup_fr_status,
                value: _status,
                items: [
                  AppSelectItem('', l.sup_fr_all_statuses),
                  AppSelectItem(FrStatus.draft, l.sup_fr_status_draft),
                  AppSelectItem(FrStatus.issued, l.sup_fr_status_issued),
                  AppSelectItem(FrStatus.paid, l.sup_fr_status_paid),
                  AppSelectItem(FrStatus.voided, l.sup_fr_status_void),
                ],
                onChanged: (v) => setState(() => _status = v ?? ''),
              ),
            ),
          ],
        ),
        SizedBox(height: t.spacing.md),
        SupAsync<List<FrStatement>>(
          value: async,
          onRetry: () => ref.invalidate(frStatementsProvider),
          builder: (rows) {
            if (rows.isEmpty) {
              return EmptyState(
                key: const ValueKey('fr-stmt-empty'),
                title: l.sup_fr_statements_empty,
                message: l.sup_fr_statements_empty_hint,
                icon: Icons.request_quote_outlined,
              );
            }
            return Column(
              children: [
                for (final s in rows)
                  Padding(
                    key: ValueKey('fr-stmt-row-${s.id}'),
                    padding: EdgeInsets.only(bottom: t.spacing.sm),
                    child: SupCard(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: () => showStatementDetail(context, s.id),
                          borderRadius: BorderRadius.circular(t.radius.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                spacing: t.spacing.sm,
                                runSpacing: t.spacing.xs,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(s.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  FrStatusBadge(status: s.status),
                                ],
                              ),
                              SizedBox(height: t.spacing.xs),
                              Text(
                                '${s.outletName} · ${supMonthLabel(s.month)}',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              SizedBox(height: t.spacing.xs),
                              Wrap(
                                spacing: t.spacing.md,
                                runSpacing: t.spacing.xs,
                                children: [
                                  Text(l.sup_fr_row_net(supMoney(s.netSales)),
                                      style: TextStyle(color: t.color.content.secondary)),
                                  Text(l.sup_fr_row_total(supMoney(s.total)),
                                      style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(l.sup_fr_row_paid(supMoney(s.amountPaid)),
                                      style: TextStyle(color: t.color.content.secondary)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
