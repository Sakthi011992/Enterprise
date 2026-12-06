import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../supply/data/supply_models.dart';
import '../../supply/domain/supply_rules.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../data/franchise_providers.dart';
import '../data/franchise_repository.dart';
import 'statement_widgets.dart';

/// Opens "New statement": pick the outlet and month, preview, create the
/// draft. Resolves to the created statement, or null when closed.
Future<FrStatement?> showNewStatementDialog(BuildContext context) =>
    showDialog<FrStatement>(context: context, builder: (_) => const _NewStatementDialog());

class _NewStatementDialog extends ConsumerStatefulWidget {
  const _NewStatementDialog();

  @override
  ConsumerState<_NewStatementDialog> createState() => _NewStatementDialogState();
}

class _NewStatementDialogState extends ConsumerState<_NewStatementDialog> {
  String? _outletId;
  String? _month;
  FrPreview? _preview;
  bool _busy = false;
  String? _error;

  String? _effectiveOutlet(List<SupOutlet> outlets) {
    if (_outletId != null && outlets.any((o) => o.id == _outletId)) return _outletId;
    return outlets.isEmpty ? null : outlets.first.id;
  }

  Future<void> _runPreview(String outletId, String month) async {
    final l = context.supL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await ref.read(franchiseRepositoryProvider).preview(outletId: outletId, month: month);
      if (mounted) setState(() => _preview = p);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create(String outletId, String month) async {
    final l = context.supL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final st = await ref.read(franchiseRepositoryProvider).create(outletId: outletId, month: month);
      if (mounted) Navigator.of(context).pop(st);
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final outlets = ref.watch(frOutletsProvider).valueOrNull ?? const <SupOutlet>[];
    final months = monthOptions(ref.read(franchiseClockProvider)());
    final outletId = _effectiveOutlet(outlets);
    final month = _month ?? months.first;
    final p = _preview;
    final shown = p != null && p.outletId == outletId && p.month == month ? p : null;
    final unlocked = shown?.unlockedDays ?? const <String>[];

    return PosDialogFrame(
      width: 600,
      title: l.sup_fr_new_title,
      subtitle: l.sup_fr_new_hint,
      actions: [
        AppButton(
          key: const ValueKey('fr-new-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(
          key: const ValueKey('fr-new-create'),
          label: l.sup_fr_create_draft,
          variant: AppButtonVariant.primary,
          onPressed: _busy || shown == null || outletId == null ? null : () => _create(outletId, month),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSelect<String>(
            key: const ValueKey('fr-new-outlet'),
            label: l.sup_fr_outlet,
            value: outletId,
            items: [for (final o in outlets) AppSelectItem(o.id, o.name)],
            onChanged: (v) => setState(() => _outletId = v),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('fr-new-month'),
            label: l.sup_fr_month,
            value: month,
            items: [for (final m in months) AppSelectItem(m, supMonthLabel(m))],
            onChanged: (v) => setState(() => _month = v),
          ),
          SizedBox(height: t.spacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('fr-new-preview'),
              label: l.sup_fr_preview,
              icon: Icons.visibility_outlined,
              loading: _busy,
              onPressed: _busy || outletId == null ? null : () => _runPreview(outletId, month),
            ),
          ),
          if (shown != null) ...[
            SizedBox(height: t.spacing.md),
            if (unlocked.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: t.spacing.md),
                child: InlineAlert(
                  key: const ValueKey('fr-new-unlocked'),
                  tone: StatusTone.warning,
                  message: l.sup_fr_unlocked_warning(
                    unlocked.length,
                    [for (final d in unlocked) supShortDate(d)].join(', '),
                  ),
                ),
              ),
            SupCard(
              child: FrFigures(
                keyPrefix: 'fr-prev',
                netSales: shown.netSales,
                royaltyPercent: shown.royaltyPercent,
                royaltyAmount: shown.royaltyAmount,
                marketingPercent: shown.marketingPercent,
                marketingAmount: shown.marketingAmount,
                gstPercent: shown.gstPercent,
                cgst: shown.cgst,
                sgst: shown.sgst,
                igst: shown.igst,
                total: shown.total,
              ),
            ),
            if (shown.supplyInvoices.isNotEmpty) ...[
              SupSectionTitle(l.sup_fr_supply_invoices),
              for (final s in shown.supplyInvoices)
                Padding(
                  key: ValueKey('fr-prev-supply-${s.indentId}'),
                  padding: EdgeInsets.only(bottom: t.spacing.xs),
                  child: Row(
                    children: [
                      Expanded(child: Text('${s.number} · ${supShortDate(s.date)}')),
                      Text(supMoney(s.total)),
                      SizedBox(width: t.spacing.sm),
                      StatusBadge(
                        label: s.dueNum > 0 ? l.sup_fr_invoice_open : l.sup_fr_invoice_paid,
                        tone: s.dueNum > 0 ? StatusTone.warning : StatusTone.success,
                      ),
                    ],
                  ),
                ),
            ],
          ],
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
