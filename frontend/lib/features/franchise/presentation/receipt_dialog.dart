import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../supply/domain/supply_rules.dart';
import '../../supply/presentation/supply_l10n.dart';
import '../../supply/presentation/supply_widgets.dart';
import '../data/franchise_models.dart';
import '../data/franchise_providers.dart';
import '../data/franchise_repository.dart';
import '../domain/franchise_rules.dart';

/// Opens "Record receipt" for [outletId]. [statementId] / [indentId] say what
/// it pays; [due] pre-fills the amount. Resolves to true when saved.
Future<bool?> showRecordReceiptDialog(
  BuildContext context, {
  required String outletId,
  String? statementId,
  String? indentId,
  num? due,
  String? subtitle,
}) =>
    showDialog<bool>(
      context: context,
      builder: (_) => _ReceiptDialog(
        outletId: outletId,
        statementId: statementId,
        indentId: indentId,
        due: due,
        subtitle: subtitle,
      ),
    );

class _ReceiptDialog extends ConsumerStatefulWidget {
  const _ReceiptDialog({required this.outletId, this.statementId, this.indentId, this.due, this.subtitle});

  final String outletId;
  final String? statementId;
  final String? indentId;
  final num? due;
  final String? subtitle;

  @override
  ConsumerState<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends ConsumerState<_ReceiptDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.due == null || widget.due! <= 0 ? '' : frAmountField(widget.due!),
  );
  late final TextEditingController _date;
  final _reference = TextEditingController();
  String _method = FrMethod.bank;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = ref.read(franchiseClockProvider)();
    _date = TextEditingController(text: supDateWire(DateTime(now.year, now.month, now.day)));
  }

  @override
  void dispose() {
    _amount.dispose();
    _date.dispose();
    _reference.dispose();
    super.dispose();
  }

  String _methodLabel(String m) {
    final l = context.supL10n;
    return switch (m) {
      FrMethod.bank => l.sup_fr_method_bank,
      FrMethod.cash => l.sup_fr_method_cash,
      FrMethod.upi => l.sup_fr_method_upi,
      _ => m,
    };
  }

  Future<void> _save() async {
    final l = context.supL10n;
    final amount = parseAmount(_amount.text);
    if (amount == null) {
      setState(() => _error = l.sup_fr_err_amount);
      return;
    }
    if (supParseDate(_date.text) == null) {
      setState(() => _error = l.sup_err_date);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(franchiseRepositoryProvider).recordReceipt(FrReceiptInput(
            outletId: widget.outletId,
            statementId: widget.statementId,
            indentId: widget.indentId,
            date: _date.text.trim(),
            amount: frAmountWire(amount),
            method: _method,
            reference: _reference.text.trim().isEmpty ? null : _reference.text.trim(),
          ));
      if (mounted) Navigator.of(context).pop(true);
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
    return PosDialogFrame(
      title: l.sup_fr_receipt_title,
      subtitle: widget.subtitle,
      actions: [
        AppButton(
          key: const ValueKey('fr-rcpt-cancel'),
          label: l.sup_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('fr-rcpt-save'),
          label: l.sup_fr_receipt_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: const ValueKey('fr-rcpt-amount'),
            label: l.sup_fr_amount,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('fr-rcpt-method'),
            label: l.sup_fr_method,
            value: _method,
            items: [for (final m in FrMethod.all) AppSelectItem(m, _methodLabel(m))],
            onChanged: (v) => setState(() => _method = v ?? FrMethod.bank),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('fr-rcpt-date'),
            label: l.sup_fr_receipt_date,
            controller: _date,
            hint: l.sup_date_hint,
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('fr-rcpt-reference'),
            label: l.sup_fr_reference,
            controller: _reference,
          ),
          SupErrorLine(_error),
        ],
      ),
    );
  }
}
