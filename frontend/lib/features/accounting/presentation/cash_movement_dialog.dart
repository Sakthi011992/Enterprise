import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart';
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../data/accounting_providers.dart';
import '../data/accounting_repository.dart';
import '../domain/accounting_rules.dart';
import 'accounting_l10n.dart';
import 'accounting_widgets.dart';

/// Counter account of a reservation cash deposit taken at the till.
const reservationDepositCounterKey = 'CUSTOMER_DEPOSITS';

/// Cash in / Cash out: money into or out of the drawer outside sales, with a
/// reason. True when recorded. Used from the POS (cashier LIMITED).
Future<bool> showCashMovementDialog(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => const CashMovementDialog(),
  );
  return ok ?? false;
}

class CashMovementDialog extends ConsumerStatefulWidget {
  const CashMovementDialog({super.key});

  @override
  ConsumerState<CashMovementDialog> createState() => _CashMovementDialogState();
}

class _CashMovementDialogState extends ConsumerState<CashMovementDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  String _type = CashMovementTypes.paidIn;
  bool _deposit = false;
  bool _busy = false;
  bool _tried = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (validateCashMovement(amountText: _amount.text, reason: _reason.text) != null) return;
    final l = context.accL10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(accountingRepositoryProvider).createCashMovement(CashMovementInput(
            type: _type,
            amount: wire2(parseRupeeInput(_amount.text)),
            reason: _reason.text.trim(),
            counterKey: _type == CashMovementTypes.paidIn && _deposit ? reservationDepositCounterKey : null,
          ));
      ref.invalidate(zPreviewProvider);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = accErrorMessage(l, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.accL10n;
    final t = context.tokens;
    final problem = _tried ? validateCashMovement(amountText: _amount.text, reason: _reason.text) : null;
    return PosDialogFrame(
      width: 480,
      title: l.acc_cash_title,
      subtitle: l.acc_cash_subtitle,
      actions: [
        AppButton(
          label: l.acc_cancel,
          variant: AppButtonVariant.ghost,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          key: const ValueKey('acc-cash-save'),
          label: l.acc_cash_record,
          variant: AppButtonVariant.primary,
          loading: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: t.spacing.sm,
            runSpacing: t.spacing.sm,
            children: [
              PosChoiceChip(
                key: const ValueKey('acc-cash-in'),
                label: l.acc_cash_in,
                selected: _type == CashMovementTypes.paidIn,
                minHeight: 48,
                onTap: () => setState(() => _type = CashMovementTypes.paidIn),
              ),
              PosChoiceChip(
                key: const ValueKey('acc-cash-out'),
                label: l.acc_cash_out,
                selected: _type == CashMovementTypes.paidOut,
                minHeight: 48,
                onTap: () => setState(() {
                  _type = CashMovementTypes.paidOut;
                  _deposit = false;
                }),
              ),
            ],
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-cash-amount'),
            label: l.acc_cash_amount,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: problem == CashError.amountInvalid ? l.acc_cash_err_amount : null,
            onChanged: (_) => setState(() {}),
          ),
          SizedBox(height: t.spacing.md),
          AppTextField(
            key: const ValueKey('acc-cash-reason'),
            label: l.acc_cash_reason,
            hint: _type == CashMovementTypes.paidIn ? l.acc_cash_reason_hint_in : l.acc_cash_reason_hint_out,
            controller: _reason,
            errorText: problem == CashError.reasonMissing ? l.acc_cash_err_reason : null,
            onChanged: (_) => setState(() {}),
          ),
          if (_type == CashMovementTypes.paidIn) ...[
            SizedBox(height: t.spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: PosChoiceChip(
                key: const ValueKey('acc-cash-deposit'),
                label: l.acc_cash_deposit_chip,
                selected: _deposit,
                minHeight: 44,
                onTap: () => setState(() => _deposit = !_deposit),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(
                l.acc_cash_deposit_hint,
                style: TextStyle(color: t.color.content.secondary, fontSize: 12),
              ),
            ),
          ],
          AccErrorLine(_error),
        ],
      ),
    );
  }
}
