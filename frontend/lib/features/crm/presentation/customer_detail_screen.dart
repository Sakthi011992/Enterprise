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
        // The form is a card; the dialog behind it is solid so the page never shows through.
        backgroundColor: dialogContext.tokens.popupSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(dialogContext.tokens.radius.lg)),
        clipBehavior: Clip.antiAlias,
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
            final allergy = c.notes != null && RegExp('allerg', caseSensitive: false).hasMatch(c.notes!);
            return SingleChildScrollView(
              padding: EdgeInsets.all(t.spacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, ref, c, canEdit: canEdit, canLoyalty: canLoyalty),
                  SizedBox(height: t.spacing.md),
                  _stats(context, c),
                  SizedBox(height: t.spacing.sm),
                  _chips(context, c),
                  if (c.notes != null && c.notes!.trim().isNotEmpty) ...[
                    SizedBox(height: t.spacing.sm),
                    InlineAlert(
                      key: const ValueKey('crm-detail-note'),
                      tone: allergy ? StatusTone.warning : StatusTone.info,
                      message: c.notes!.trim(),
                    ),
                  ],
                  SizedBox(height: t.spacing.md),
                  AppCard(
                    title: 'Timeline',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.crm_upcoming_title, style: TextStyle(color: t.color.content.secondary)),
                        SizedBox(height: t.spacing.xs),
                        if (d.upcoming.isEmpty)
                          Text(l.crm_upcoming_empty)
                        else
                          for (final r in d.upcoming) _reservationRow(context, r),
                        SizedBox(height: t.spacing.md),
                        Text(l.crm_visits_title, style: TextStyle(color: t.color.content.secondary)),
                        SizedBox(height: t.spacing.xs),
                        if (d.visits.isEmpty)
                          Text(l.crm_visits_empty, key: const ValueKey('crm-visits-empty'))
                        else
                          for (final v in d.visits) _visitRow(context, v),
                      ],
                    ),
                  ),
                  SizedBox(height: t.spacing.md),
                  _contact(context, c),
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

  /// Avatar, name, tier, birthday and WhatsApp consent, with WhatsApp / Book
  /// and the edit actions.
  Widget _header(BuildContext context, WidgetRef ref, CrmCustomer c, {required bool canEdit, required bool canLoyalty}) {
    final l = context.crmL10n;
    final t = context.tokens;
    final parts = c.name.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    final initials = parts.isEmpty
        ? '?'
        : (parts.length == 1 ? parts.first[0] : '${parts.first[0]}${parts.last[0]}').toUpperCase();
    final birthday = birthdayDisplay(c.birthday);
    final sub = [
      if (birthday.isNotEmpty) 'Birthday $birthday',
      if (c.consent.whatsapp) 'WhatsApp opted in',
      if (c.phoneMasked != null) c.phoneMasked!,
    ].join(' · ');
    final actions = <Widget>[
      if (!c.erased)
        AppButton(
          key: const ValueKey('crm-detail-book'),
          label: 'Book',
          icon: Icons.event_seat_outlined,
          variant: AppButtonVariant.primary,
          onPressed: () => context.go('/customers?tab=reservations'),
        ),
      if (!c.erased)
        AppButton(
          key: const ValueKey('crm-detail-edit'),
          label: canEdit ? l.crm_edit : l.crm_view,
          variant: AppButtonVariant.ghost,
          onPressed: () => _edit(context, ref, c),
        ),
      if (canLoyalty && !c.erased)
        AppButton(
          key: const ValueKey('crm-detail-adjust'),
          label: l.crm_adjust_points,
          variant: AppButtonVariant.ghost,
          onPressed: () async {
            final updated = await showAdjustPointsDialog(context, customer: c);
            if (updated != null) _refresh(ref);
          },
        ),
      if (canLoyalty && !c.erased)
        AppButton(
          key: const ValueKey('crm-detail-erase'),
          label: l.crm_erase_button,
          variant: AppButtonVariant.ghost,
          onPressed: () async {
            final erased = await showEraseDialog(context, customer: c);
            if (erased != null) _refresh(ref);
          },
        ),
    ];
    return AppCard(
      child: Wrap(
        spacing: t.spacing.md,
        runSpacing: t.spacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconButton(icon: Icons.arrow_back, tooltip: l.crm_back, onPressed: () => _back(context)),
              SizedBox(width: t.spacing.xs),
              CircleAvatar(
                radius: BackOfficeTokens.avatar / 2 + 4,
                backgroundColor: context.ext.accentSubtle,
                child: Text(initials,
                    style: TextStyle(fontWeight: FontWeight.w700, color: context.ext.onAccentSubtle)),
              ),
              SizedBox(width: t.spacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: t.spacing.sm,
                    children: [
                      Text(c.name,
                          key: const ValueKey('crm-detail-name'),
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      if (c.erased) StatusBadge(label: l.crm_erased_badge, tone: StatusTone.danger),
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Text(sub, style: TextStyle(color: t.color.content.secondary)),
                ],
              ),
            ],
          ),
          Wrap(spacing: t.spacing.sm, runSpacing: t.spacing.sm, children: actions),
        ],
      ),
    );
  }

  /// Tier and points as chips under the stats.
  Widget _chips(BuildContext context, CrmCustomer c) {
    final t = context.tokens;
    return Wrap(
      spacing: t.spacing.sm,
      runSpacing: t.spacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CrmTierBadge(tier: c.tier),
        Container(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: 2),
          decoration: BoxDecoration(
            color: context.ext.brassSubtle,
            borderRadius: BorderRadius.circular(t.radius.pill),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.workspace_premium_outlined, size: 14, color: context.ext.onBrassSubtle),
            SizedBox(width: t.spacing.xs),
            Text(formatCount(c.pointsBalance),
                key: const ValueKey('crm-stat-points'),
                style: TextStyle(fontWeight: FontWeight.w600, color: context.ext.onBrassSubtle)),
            Text(' pts', style: TextStyle(color: context.ext.onBrassSubtle)),
          ]),
        ),
      ],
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
          tile('crm-stat-visits', l.crm_col_visits, formatCount(c.visits)),
          tile('crm-stat-spend', l.crm_col_spend, formatWire(c.lifetimeSpend)),
          tile('crm-stat-last', l.crm_col_last_visit, crmLastVisitLabel(l, c.lastVisitAt)),
          tile('crm-stat-avg', 'Avg bill',
              c.visits == 0 ? '—' : formatRupees((num.tryParse(c.lifetimeSpend) ?? 0) / c.visits)),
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
          Icon(Icons.circle, size: 8, color: t.color.background.accent),
          SizedBox(width: t.spacing.sm),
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
