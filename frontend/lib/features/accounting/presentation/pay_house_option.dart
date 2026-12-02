import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../../pos/presentation/pos_format.dart';
import '../data/accounting_models.dart';
import '../domain/pay_house.dart';
import 'accounting_l10n.dart';

/// "House account" on the Pay screen. Shows nothing unless the order's
/// customer has an enabled house account. It shows the balance and limit,
/// and is disabled when the account is at its limit. The Pay screen owns the
/// toggle and the amount text; this only draws them.
class PayHouseOption extends StatelessWidget {
  const PayHouseOption({
    super.key,
    required this.info,
    required this.due,
    required this.on,
    required this.amountController,
    required this.applied,
    required this.onToggle,
    required this.onAmountChanged,
  });

  final HouseAccountInfo? info;

  /// The share's due after points and deposit, in rupees.
  final double due;
  final bool on;
  final TextEditingController amountController;

  /// What the toggle currently resolves to, in rupees.
  final double applied;
  final VoidCallback onToggle;
  final VoidCallback onAmountChanged;

  @override
  Widget build(BuildContext context) {
    final account = info;
    if (!houseOptionAvailable(account)) return const SizedBox.shrink();
    final l = context.accL10n;
    final t = context.tokens;
    final over = houseOverLimit(account);
    final limit = account!.limitValue;
    final balance = formatRupees(account.balanceValue, alwaysPaise: true);
    final label = limit == null
        ? l.acc_pay_house_chip_nolimit(balance)
        : l.acc_pay_house_chip(balance, formatRupees(limit, alwaysPaise: true));
    final cap = houseCap(account, due);

    return Column(
      key: const ValueKey('pay-house-option'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.acc_pay_house_title, style: TextStyle(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.xs),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            PosChoiceChip(
              key: const ValueKey('pay-house-chip'),
              label: label,
              selected: on && !over,
              minHeight: 48,
              onTap: over ? null : onToggle,
            ),
          ],
        ),
        if (over)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              l.acc_pay_house_over,
              key: const ValueKey('pay-house-over'),
              style: TextStyle(color: t.color.content.danger, fontSize: 12),
            ),
          ),
        if (on && !over) ...[
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('pay-house-amount'),
            label: l.acc_pay_house_amount,
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            helperText: limit == null
                ? l.acc_pay_house_hint_nolimit
                : l.acc_pay_house_hint(formatRupees(cap, alwaysPaise: true)),
            onChanged: (_) => onAmountChanged(),
          ),
        ],
        if (applied > 0)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              l.acc_pay_house_applied(formatRupees(applied, alwaysPaise: true)),
              key: const ValueKey('pay-applied-house'),
              style: TextStyle(color: t.color.content.primary, fontWeight: FontWeight.w600),
            ),
          ),
        SizedBox(height: t.spacing.lg),
      ],
    );
  }
}
