import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/platform_models.dart';
import '../../data/platform_providers.dart';
import '../platform_l10n.dart';
import '../platform_widgets.dart';

/// Records a bank / UPI / cheque payment against an invoice. Resolves to true when recorded.
Future<bool?> showRecordPaymentDialog(BuildContext context, PlatformInvoice invoice) =>
    showDialog<bool>(context: context, builder: (_) => RecordPaymentDialog(invoice: invoice));

class RecordPaymentDialog extends ConsumerStatefulWidget {
  const RecordPaymentDialog({super.key, required this.invoice});

  final PlatformInvoice invoice;

  @override
  ConsumerState<RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends ConsumerState<RecordPaymentDialog> {
  late final TextEditingController _date =
      TextEditingController(text: pltDay(ref.read(platformClockProvider)()));
  final _reference = TextEditingController();
  String _method = 'UPI';
  bool _submitted = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _date.dispose();
    _reference.dispose();
    super.dispose();
  }

  bool get _dateOk => DateTime.tryParse(_date.text.trim()) != null;

  Future<void> _save() async {
    final l = context.pltL10n;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (_reference.text.trim().isEmpty || !_dateOk) return;
    setState(() => _busy = true);
    try {
      await ref.read(platformRevenueRepositoryProvider).recordPayment(
            widget.invoice.id,
            paidAt: _date.text.trim(),
            method: _method,
            reference: _reference.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pltErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.pltL10n;
    final t = context.tokens;
    return PltDialog(
      title: l.plt_pay_title(widget.invoice.number),
      width: 440,
      actions: [
        AppButton(
          key: const ValueKey('plt-pay-cancel'),
          label: l.plt_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('plt-pay-save'),
          label: l.plt_pay_save,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.plt_pay_amount(pltMoney(widget.invoice.total))),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('plt-pay-date'),
            label: l.plt_pay_date,
            controller: _date,
            errorText: _submitted && !_dateOk ? l.plt_err_date : null,
          ),
          SizedBox(height: t.spacing.md),
          AppSelect<String>(
            key: const ValueKey('plt-pay-method'),
            label: l.plt_pay_method,
            value: _method,
            items: [
              AppSelectItem('BANK', l.plt_method_bank),
              AppSelectItem('UPI', l.plt_method_upi),
              AppSelectItem('CHEQUE', l.plt_method_cheque),
              AppSelectItem('OTHER', l.plt_method_other),
            ],
            onChanged: (v) => setState(() => _method = v ?? _method),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('plt-pay-reference'),
            label: l.plt_pay_reference,
            controller: _reference,
            errorText: _submitted && _reference.text.trim().isEmpty ? l.plt_err_required : null,
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            SizedBox(height: t.spacing.md),
            InlineAlert(key: const ValueKey('plt-pay-error'), message: _error!),
          ],
        ],
      ),
    );
  }
}
