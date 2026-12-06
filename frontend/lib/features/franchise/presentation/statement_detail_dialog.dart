import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/permission_keys.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session.dart';
import '../../../core/ui/ui.dart';
import '../../supply/data/outlet_directory.dart';
import '../../supply/domain/supply_rules.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../data/franchise_providers.dart';
import '../data/franchise_repository.dart';
import 'receipt_dialog.dart';
import 'statement_widgets.dart';

/// Opens a statement: figures, receipts, and Issue, Void, Record receipt and
/// PDF.
Future<void> showStatementDetail(BuildContext context, String id) =>
    showDialog<void>(context: context, builder: (_) => _StatementDetail(id: id));

class _StatementDetail extends ConsumerStatefulWidget {
  const _StatementDetail({required this.id});

  final String id;

  @override
  ConsumerState<_StatementDetail> createState() => _StatementDetailState();
}

class _StatementDetailState extends ConsumerState<_StatementDetail> {
  bool _busy = false;
  String? _error;

  void _refresh() {
    ref.invalidate(frStatementProvider(widget.id));
    ref.invalidate(frStatementsProvider);
    ref.invalidate(frAccountProvider);
  }

  Future<void> _run(Future<void> Function() action) async {
    final l = context.supL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = supErrorMessage(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issue(FrStatement s) => _run(() async {
        final done = await ref.read(franchiseRepositoryProvider).issue(s.id);
        _refresh();
        if (mounted) showAppToast(context, context.supL10n.sup_fr_toast_issued(done.number));
      });

  Future<void> _void(FrStatement s) async {
    final l = context.supL10n;
    final ok = await showConfirmDialog(
      context,
      title: l.sup_fr_void_title(s.number),
      message: l.sup_fr_void_message,
      confirmLabel: l.sup_fr_void_confirm,
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await ref.read(franchiseRepositoryProvider).voidStatement(s.id);
      _refresh();
      if (mounted) showAppToast(context, context.supL10n.sup_fr_toast_voided(s.number));
    });
  }

  Future<void> _receipt(FrStatement s) async {
    final l = context.supL10n;
    final saved = await showRecordReceiptDialog(
      context,
      outletId: s.outletId,
      statementId: s.id,
      due: s.dueNum,
      subtitle: l.sup_fr_receipt_for(s.number, supMoney(s.dueNum.toStringAsFixed(2))),
    );
    if (saved == true && mounted) {
      _refresh();
      showAppToast(context, l.sup_fr_toast_receipt);
    }
  }

  Future<void> _pdf(FrStatement s) => _run(() async {
        final file = await ref.read(franchiseRepositoryProvider).pdf(s.id);
        await ref.read(franchiseFileSaverProvider)(file);
        if (mounted) showAppToast(context, context.supL10n.sup_fr_toast_pdf(file.filename));
      });

  @override
  Widget build(BuildContext context) {
    final l = context.supL10n;
    final t = context.tokens;
    final async = ref.watch(frStatementProvider(widget.id));
    final franchiseSession = ref.watch(currentSupOutletProvider).valueOrNull?.isFranchise ?? false;
    final canEdit = can(ref, Perm.franchiseManage, AccessLevel.edit) && !franchiseSession;
    final s = async.valueOrNull;
    return PosDialogFrame(
      width: 640,
      title: s?.number ?? l.sup_fr_statement,
      subtitle: s == null ? null : '${s.outletName} · ${supMonthLabel(s.month)}',
      actions: [
        if (s != null && canEdit && s.status == FrStatus.draft)
          AppButton(
            key: const ValueKey('fr-detail-issue'),
            label: l.sup_fr_issue,
            variant: AppButtonVariant.primary,
            loading: _busy,
            onPressed: _busy ? null : () => _issue(s),
          ),
        if (s != null && canEdit && s.status == FrStatus.issued && s.dueNum > 0)
          AppButton(
            key: const ValueKey('fr-detail-receipt'),
            label: l.sup_fr_record_receipt,
            variant: AppButtonVariant.primary,
            onPressed: _busy ? null : () => _receipt(s),
          ),
        if (s != null && canEdit && s.status == FrStatus.issued && s.paidNum <= 0)
          AppButton(
            key: const ValueKey('fr-detail-void'),
            label: l.sup_fr_void,
            variant: AppButtonVariant.danger,
            onPressed: _busy ? null : () => _void(s),
          ),
        if (s != null && s.status != FrStatus.draft)
          AppButton(
            key: const ValueKey('fr-detail-pdf'),
            label: l.sup_fr_pdf,
            icon: Icons.picture_as_pdf_outlined,
            onPressed: _busy ? null : () => _pdf(s),
          ),
        AppButton(
          key: const ValueKey('fr-detail-close'),
          label: l.sup_close,
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: SupAsync<FrStatement>(
        value: async,
        onRetry: () => ref.invalidate(frStatementProvider(widget.id)),
        builder: (st) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: FrStatusBadge(status: st.status)),
            SizedBox(height: t.spacing.sm),
            SupKeyValue(
              label: l.sup_fr_period,
              value: '${supShortDate(st.periodStart)} – ${supShortDate(st.periodEnd)}',
            ),
            FrFigures(
              keyPrefix: 'fr-detail',
              netSales: st.netSales,
              royaltyPercent: st.royaltyPercent,
              royaltyAmount: st.royaltyAmount,
              marketingPercent: st.marketingPercent,
              marketingAmount: st.marketingAmount,
              gstPercent: st.gstPercent,
              cgst: st.cgst,
              sgst: st.sgst,
              igst: st.igst,
              total: st.total,
            ),
            const Divider(),
            SupKeyValue(
              label: l.sup_fr_paid,
              value: supMoney(st.amountPaid),
              valueKey: const ValueKey('fr-detail-paid'),
            ),
            SupKeyValue(
              label: l.sup_fr_due,
              value: supMoney(st.dueNum.toStringAsFixed(2)),
              strong: true,
              valueKey: const ValueKey('fr-detail-due'),
            ),
            if (st.receipts.isNotEmpty) ...[
              SupSectionTitle(l.sup_fr_receipts),
              for (final r in st.receipts)
                Padding(
                  key: ValueKey('fr-detail-receipt-${r.id}'),
                  padding: EdgeInsets.only(bottom: t.spacing.xs),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [supShortDate(r.date), r.method, if (r.reference != null) r.reference!].join(' · '),
                        ),
                      ),
                      Text(supMoney(r.amount)),
                    ],
                  ),
                ),
            ],
            SupErrorLine(_error),
          ],
        ),
      ),
    );
  }
}
