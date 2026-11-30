import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/crm_models.dart';
import '../data/crm_providers.dart';
import '../domain/crm_rules.dart';
import 'crm_l10n.dart';
import 'crm_widgets.dart';
import 'customer_dialogs.dart';
import 'customer_form.dart';

/// `/customers/:id`: profile, visit history, upcoming bookings and the points
/// ledger of one customer.
class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  void _refresh(WidgetRef ref) {
    ref.invalidate(crmCustomerDetailProvider(customerId));
    ref.invalidate(crmLedgerProvider(customerId));
    ref.invalidate(crmCustomersProvider);
  }

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/customers');
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, CrmCustomer c) async {
    final canEdit = ref.read(canProvider((Perm.crmCustomers, AccessLevel.edit)));
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(dialogContext.tokens.spacing.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: CustomerFormPanel(
              customer: c,
              canEdit: canEdit,
              onSaved: (_) {
                Navigator.of(dialogContext).pop();
                _refresh(ref);
              },
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.crmL10n;
    final t = context.tokens;
    final canView = can(ref, Perm.crmCustomers, AccessLevel.view);
    final canEdit = can(ref, Perm.crmCustomers, AccessLevel.edit);
    final canLoyalty = can(ref, Perm.crmLoyalty, AccessLevel.edit);
    if (!canView) {
      return Scaffold(body: SafeArea(child: EmptyState(title: l.crm_no_access)));
    }
    final detail = ref.watch(crmCustomerDetailProvider(customerId));
    return Scaffold(
      body: SafeArea(
        child: detail.when(
          loading: () => const DelayedSkeleton(child: SkeletonList()),
          error: (e, _) => ErrorState(
            message: crmErrorMessage(l, e),
            onRetry: () => ref.invalidate(crmCustomerDetailProvider(customerId)),
          ),
          data: (d) {
            final c = d.customer;
            return SingleChildScrollView(
              padding: EdgeInsets.all(t.spacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppIconButton(icon: Icons.arrow_back, tooltip: l.crm_back, onPressed: () => _back(context)),
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: t.spacing.sm,
                          children: [
                            Text(c.name,
                                key: const ValueKey('crm-detail-name'),
                                style: Theme.of(context).textTheme.headlineSmall),
                            CrmTierBadge(tier: c.tier),
                            if (c.erased) StatusBadge(label: l.crm_erased_badge, tone: StatusTone.danger),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: t.spacing.md),
                  _stats(context, c),
                  SizedBox(height: t.spacing.md),
                  Wrap(
                    spacing: t.spacing.sm,
                    runSpacing: t.spacing.sm,
                    children: [
                      if (!c.erased)
                        AppButton(
                          key: const ValueKey('crm-detail-edit'),
                          label: canEdit ? l.crm_edit : l.crm_view,
                          onPressed: () => _edit(context, ref, c),
                        ),
                      if (canLoyalty && !c.erased)
                        AppButton(
                          key: const ValueKey('crm-detail-adjust'),
                          label: l.crm_adjust_points,
                          onPressed: () async {
                            final updated = await showAdjustPointsDialog(context, customer: c);
                            if (updated != null) _refresh(ref);
                          },
                        ),
                      if (canLoyalty && !c.erased)
                        AppButton(
                          key: const ValueKey('crm-detail-erase'),
                          label: l.crm_erase_button,
                          variant: AppButtonVariant.danger,
                          onPressed: () async {
                            final erased = await showEraseDialog(context, customer: c);
                            if (erased != null) _refresh(ref);
                          },
                        ),
                    ],
                  ),
                  SizedBox(height: t.spacing.md),
                  _contact(context, c),
                  SizedBox(height: t.spacing.md),
                  AppCard(
                    title: l.crm_visits_title,
                    child: d.visits.isEmpty
                        ? Text(l.crm_visits_empty, key: const ValueKey('crm-visits-empty'))
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [for (final v in d.visits) _visitRow(context, v)],
                          ),
                  ),
                  SizedBox(height: t.spacing.md),
                  AppCard(
                    title: l.crm_upcoming_title,
                    child: d.upcoming.isEmpty
                        ? Text(l.crm_upcoming_empty)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [for (final r in d.upcoming) _reservationRow(context, r)],
                          ),
                  ),
                  SizedBox(height: t.spacing.md),
                  _ledger(context, ref),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _stats(BuildContext context, CrmCustomer c) {
    final l = context.crmL10n;
    final t = context.tokens;
    return LayoutBuilder(builder: (context, box) {
      final columns = box.maxWidth >= 720 ? 4 : 2;
      final gap = t.spacing.md;
      final width = ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
      Widget tile(String key, String label, String value) => SizedBox(
            width: width,
            child: CrmStatTile(label: label, value: value, valueKey: ValueKey(key)),
          );
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          tile('crm-stat-points', l.crm_form_points, formatCount(c.pointsBalance)),
          tile('crm-stat-visits', l.crm_col_visits, formatCount(c.visits)),
          tile('crm-stat-spend', l.crm_col_spend, formatWire(c.lifetimeSpend)),
          tile('crm-stat-last', l.crm_col_last_visit, crmLastVisitLabel(l, c.lastVisitAt)),
        ],
      );
    });
  }

  Widget _contact(BuildContext context, CrmCustomer c) {
    final l = context.crmL10n;
    final t = context.tokens;
    final consent = [
      if (c.consent.whatsapp) l.crm_consent_whatsapp,
      if (c.consent.sms) l.crm_consent_sms,
      if (c.consent.email) l.crm_consent_email,
    ];
    Widget row(String label, String value) => Padding(
          padding: EdgeInsets.only(bottom: t.spacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 130, child: Text(label, style: TextStyle(color: t.color.content.secondary))),
              Expanded(child: Text(value)),
            ],
          ),
        );
    return AppCard(
      title: l.crm_contact_title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(l.crm_form_phone, c.phoneMasked ?? l.crm_no_phone),
          row(l.crm_form_email, c.email ?? '—'),
          row(l.crm_form_birthday, birthdayDisplay(c.birthday).isEmpty ? '—' : birthdayDisplay(c.birthday)),
          row(l.crm_form_notes, c.notes ?? '—'),
          row(l.crm_form_consent, consent.isEmpty ? l.crm_consent_none : consent.join(', ')),
        ],
      ),
    );
  }

  Widget _visitRow(BuildContext context, CrmVisit v) {
    final l = context.crmL10n;
    final t = context.tokens;
    final when = v.paidAt == null ? '—' : shortDate(v.paidAt!);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
      child: Row(
        key: ValueKey('crm-visit-${v.orderId}'),
        children: [
          Expanded(
            child: Text(
              '${v.invoiceNumber ?? l.crm_visit_no_invoice} · $when',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Text(formatWire(v.total)),
          SizedBox(width: t.spacing.md),
          Text(
            l.crm_visit_points(v.pointsEarned, v.pointsRedeemed),
            style: TextStyle(color: t.color.content.secondary),
          ),
        ],
      ),
    );
  }

  Widget _reservationRow(BuildContext context, CrmUpcomingReservation r) {
    final l = context.crmL10n;
    final when = r.startAt == null ? '—' : shortDateTime(r.startAt!);
    final tables = r.tableNames.isEmpty ? '' : ' · ${r.tableNames.join(' + ')}';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.tokens.spacing.xs),
      child: Text('$when · ${l.crm_party_of(r.partySize)}$tables · ${r.status}'),
    );
  }

  Widget _ledger(BuildContext context, WidgetRef ref) {
    final l = context.crmL10n;
    final t = context.tokens;
    final ledger = ref.watch(crmLedgerProvider(customerId));
    return AppCard(
      title: l.crm_ledger_title,
      child: ledger.when(
        loading: () => const DelayedSkeleton(child: SkeletonList(rows: 3)),
        error: (e, _) => ErrorState(
          message: crmErrorMessage(l, e),
          onRetry: () => ref.invalidate(crmLedgerProvider(customerId)),
        ),
        data: (rows) => rows.isEmpty
            ? Text(l.crm_ledger_empty)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in rows)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                      child: Row(
                        key: ValueKey('crm-ledger-${e.id}'),
                        children: [
                          SizedBox(width: 90, child: Text(crmLedgerTypeLabel(l, e.type))),
                          SizedBox(
                            width: 80,
                            child: Text(
                              e.points > 0 ? '+${formatCount(e.points)}' : formatCount(e.points),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              [
                                if (e.reason != null) e.reason!,
                                if (e.createdAt != null) shortDate(e.createdAt!),
                              ].join(' · '),
                              style: TextStyle(color: t.color.content.secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
