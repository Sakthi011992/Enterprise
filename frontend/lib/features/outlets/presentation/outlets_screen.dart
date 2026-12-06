import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../ho/presentation/mo_l10n.dart';
import '../data/outlets_models.dart';
import '../data/outlets_repository.dart';
import 'outlet_edit_dialog.dart';
import 'outlet_wizard.dart';

/// Settings > Outlets (PLAN 2.7): one card per outlet with kind and ownership
/// badges, GSTIN, counts and the franchise terms; the new-outlet wizard and
/// the edit dialog need `outlets.manage` EDIT.
class OutletsScreen extends ConsumerWidget {
  const OutletsScreen({super.key});

  Future<void> _newOutlet(BuildContext context, WidgetRef ref, List<Outlet> outlets) async {
    final l = context.moL10n;
    final result = await showDialog<CreateOutletResult>(
      context: context,
      builder: (_) => OutletWizardDialog(outlets: outlets),
    );
    if (result == null) return;
    ref.invalidate(outletsListProvider);
    if (context.mounted) {
      final copied = clonedSummary(l, result.cloned);
      showAppToast(
        context,
        copied.isEmpty ? l.mo_outlets_created(result.outlet.name) : '${l.mo_outlets_created(result.outlet.name)} $copied',
      );
    }
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Outlet outlet) async {
    final l = context.moL10n;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => OutletEditDialog(outlet: outlet),
    );
    if (saved != true) return;
    ref.invalidate(outletsListProvider);
    if (context.mounted) showAppToast(context, l.mo_outlets_saved);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final l = context.moL10n;
    final canEdit = can(ref, Perm.outletsManage, AccessLevel.edit);
    final outlets = ref.watch(outletsListProvider);
    final list = outlets.valueOrNull ?? const <Outlet>[];

    Widget body;
    if (outlets.hasError && !outlets.hasValue) {
      body = ErrorState(
        message: moErrorMessage(l, outlets.error!),
        onRetry: () => ref.invalidate(outletsListProvider),
      );
    } else if (!outlets.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else if (list.isEmpty) {
      body = EmptyState(
        title: l.mo_outlets_empty_title,
        message: l.mo_outlets_empty_message,
        actionLabel: canEdit ? l.mo_outlets_new : null,
        onAction: canEdit ? () => _newOutlet(context, ref, list) : null,
      );
    } else {
      body = LayoutBuilder(builder: (context, c) {
        final two = c.maxWidth >= moTableMinWidth;
        final cardWidth = two ? (c.maxWidth - t.spacing.md) / 2 : c.maxWidth;
        return SingleChildScrollView(
          child: Wrap(
            spacing: t.spacing.md,
            runSpacing: t.spacing.md,
            children: [
              for (final o in list)
                SizedBox(
                  width: cardWidth,
                  child: _OutletCard(
                    outlet: o,
                    onEdit: canEdit ? () => _edit(context, ref, o) : null,
                  ),
                ),
            ],
          ),
        );
      });
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(t.spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeader(
                title: l.mo_outlets_title,
                breadcrumb: l.mo_outlets_breadcrumb,
                actions: [
                  if (canEdit)
                    AppButton(
                      key: const ValueKey('mo-outlet-new'),
                      label: l.mo_outlets_new,
                      icon: Icons.add,
                      variant: AppButtonVariant.primary,
                      onPressed: outlets.hasValue ? () => _newOutlet(context, ref, list) : null,
                    ),
                ],
              ),
              SizedBox(height: t.spacing.sm),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutletCard extends StatelessWidget {
  const _OutletCard({required this.outlet, required this.onEdit});

  final Outlet outlet;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.moL10n;
    final text = Theme.of(context).textTheme;
    final o = outlet;
    final muted = text.bodySmall?.copyWith(color: t.color.content.secondary);
    final fr = o.franchise;
    return AppCard(
      key: ValueKey('mo-outlet-${o.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.name, style: text.titleMedium),
                    Text(o.code, style: muted),
                  ],
                ),
              ),
              if (onEdit != null)
                AppButton(
                  key: ValueKey('mo-outlet-edit-${o.id}'),
                  label: l.mo_outlets_edit,
                  icon: Icons.edit_outlined,
                  onPressed: onEdit,
                ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          Wrap(
            spacing: t.spacing.xs,
            runSpacing: t.spacing.xs,
            children: [
              StatusBadge(
                key: ValueKey('mo-outlet-kind-${o.id}'),
                label: o.isCentralKitchen ? l.mo_outlet_kind_ck : l.mo_outlet_kind_outlet,
                tone: o.isCentralKitchen ? StatusTone.info : StatusTone.neutral,
              ),
              StatusBadge(
                key: ValueKey('mo-outlet-own-${o.id}'),
                label: o.isFranchise ? l.mo_outlet_franchise : l.mo_outlet_company,
                tone: o.isFranchise ? StatusTone.warning : StatusTone.success,
              ),
              if (!o.isActive) StatusBadge(label: l.mo_outlet_inactive),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          if (o.legalName != null) Text(o.legalName!),
          Text(
            o.gstin == null ? l.mo_outlet_no_gstin : l.mo_outlet_gstin(o.gstin!, o.stateCode ?? '—'),
            key: ValueKey('mo-outlet-gstin-${o.id}'),
            style: muted,
          ),
          if (o.invoicePrefix != null) Text(l.mo_outlet_invoice_prefix(o.invoicePrefix!), style: muted),
          if (o.address != null) Text(o.address!, style: muted),
          SizedBox(height: t.spacing.xs),
          Text(
            l.mo_outlet_counts(o.counts.users, o.counts.tables, o.counts.devices),
            key: ValueKey('mo-outlet-counts-${o.id}'),
            style: muted,
          ),
          if (fr != null) ...[
            SizedBox(height: t.spacing.sm),
            Container(
              key: ValueKey('mo-outlet-franchise-${o.id}'),
              padding: EdgeInsets.all(t.spacing.sm),
              decoration: BoxDecoration(
                color: context.ext.subtleFill,
                borderRadius: BorderRadius.circular(t.radius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.mo_fr_terms_title, style: text.labelMedium),
                  Text(fr.franchiseeName),
                  Text(
                    l.mo_fr_terms_value(fr.royaltyPercent, fr.marketingFeePercent, fr.supplyMarkupPercent),
                    style: muted,
                  ),
                  Text(l.mo_fr_since(fr.startDate), style: muted),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
