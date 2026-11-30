import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../pos/presentation/dialogs/dialog_frame.dart' show PosChoiceChip;
import '../../pos/presentation/pos_format.dart';
import '../data/crm_models.dart';
import '../domain/crm_rules.dart';
import '../domain/pay_extras.dart';
import 'crm_l10n.dart';

/// "Redeem points" and "Reservation deposit" on the Pay screen. Shows nothing
/// when the order has no customer with points and no paid deposit. The Pay
/// screen owns the toggles and the points text; this only draws them.
class PayCrmExtras extends StatelessWidget {
  const PayCrmExtras({
    super.key,
    required this.due,
    required this.loyalty,
    required this.deposit,
    required this.loyaltyOn,
    required this.pointsController,
    required this.depositOn,
    required this.extras,
    required this.onLoyalty,
    required this.onDeposit,
    required this.onPointsChanged,
  });

  /// The share's due, in rupees.
  final double due;
  final OrderLoyalty? loyalty;
  final ReservationDeposit? deposit;
  final bool loyaltyOn;
  final TextEditingController pointsController;
  final bool depositOn;

  /// What the toggles currently resolve to.
  final PayExtras extras;
  final VoidCallback onLoyalty;
  final VoidCallback onDeposit;
  final VoidCallback onPointsChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.crmL10n;
    final t = context.tokens;
    final loyal = loyalty;
    final dep = deposit;
    final cap = loyaltyCapFor(loyal, due);
    final showLoyalty = loyal != null && loyal.hasCustomer && loyal.redeemablePoints > 0 && cap > 0;
    final showDeposit = dep != null && dep.available;
    if (!showLoyalty && !showDeposit) return const SizedBox.shrink();
    final pointValue = loyal?.pointValue ?? 0.25;
    final balance = loyal?.balance ?? 0;
    final depositAmount = dep?.amount ?? '0.00';

    return Column(
      key: const ValueKey('pay-crm-extras'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.crm_pay_title, style: TextStyle(color: t.color.content.secondary)),
        SizedBox(height: t.spacing.xs),
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            if (showLoyalty)
              PosChoiceChip(
                key: const ValueKey('pay-redeem-chip'),
                label: l.crm_pay_redeem_chip(
                  formatCount(cap),
                  formatRupees(pointsValue(cap, pointValue), alwaysPaise: true),
                ),
                selected: loyaltyOn,
                minHeight: 48,
                onTap: onLoyalty,
              ),
            if (showDeposit)
              PosChoiceChip(
                key: const ValueKey('pay-deposit-chip'),
                label: l.crm_pay_deposit_chip(formatWire(depositAmount, alwaysPaise: true)),
                selected: depositOn,
                minHeight: 48,
                onTap: onDeposit,
              ),
          ],
        ),
        if (showLoyalty && loyaltyOn) ...[
          SizedBox(height: t.spacing.sm),
          AppTextField(
            key: const ValueKey('pay-points-field'),
            label: l.crm_pay_points_label(formatCount(cap)),
            controller: pointsController,
            keyboardType: TextInputType.number,
            helperText: l.crm_pay_points_hint(
              formatCount(balance),
              formatRupees(pointsValue(extras.points, pointValue), alwaysPaise: true),
            ),
            onChanged: (_) => onPointsChanged(),
          ),
        ],
        if (extras.hasLoyalty)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              l.crm_pay_applied_points(
                formatCount(extras.points),
                formatRupees(extras.loyaltyAmount, alwaysPaise: true),
              ),
              key: const ValueKey('pay-applied-points'),
              style: TextStyle(color: t.color.content.primary, fontWeight: FontWeight.w600),
            ),
          ),
        if (extras.hasDeposit)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              l.crm_pay_applied_deposit(formatRupees(extras.depositAmount, alwaysPaise: true)),
              key: const ValueKey('pay-applied-deposit'),
              style: TextStyle(color: t.color.content.primary, fontWeight: FontWeight.w600),
            ),
          ),
        if (showDeposit && depositOn)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.xs),
            child: Text(
              l.crm_pay_deposit_note,
              style: TextStyle(color: t.color.content.muted, fontSize: 12),
            ),
          ),
        SizedBox(height: t.spacing.lg),
      ],
    );
  }
}
