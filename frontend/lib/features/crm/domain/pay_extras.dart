/// What the Pay screen takes off a share before cash, UPI and card: points
/// redeemed and a reservation deposit. Pure, so the tests can check it.
library;

import '../data/crm_models.dart';
import 'crm_rules.dart';

class PayExtras {
  const PayExtras({
    this.points = 0,
    this.loyaltyAmount = 0,
    this.depositAmount = 0,
    this.depositMethod = 'CASH',
  });

  static const none = PayExtras();

  /// Points redeemed, and their value in rupees (points x point value).
  final int points;
  final double loyaltyAmount;

  /// Deposit applied in rupees, with the method it was taken by.
  final double depositAmount;
  final String depositMethod;

  bool get hasLoyalty => points > 0 && loyaltyAmount > 0;
  bool get hasDeposit => depositAmount > 0;
  bool get isNone => !hasLoyalty && !hasDeposit;
}

double _paise(num v) => (v * 100).round() / 100;

/// The most points that can go on a share of [due] rupees.
int loyaltyCapFor(OrderLoyalty? loyalty, double due) {
  if (loyalty == null || !loyalty.hasCustomer) return 0;
  return redeemCap(redeemable: loyalty.redeemablePoints, pointValue: loyalty.pointValue, due: due);
}

/// Works out the lines from the toggles. An empty [pointsText] means "as many
/// as allowed". The deposit is capped by what is still due after the points.
PayExtras resolvePayExtras({
  required double due,
  OrderLoyalty? loyalty,
  bool loyaltyOn = false,
  String pointsText = '',
  ReservationDeposit? deposit,
  bool depositOn = false,
}) {
  var points = 0;
  var loyaltyAmount = 0.0;
  if (loyaltyOn && loyalty != null) {
    final cap = loyaltyCapFor(loyalty, due);
    points = pointsText.trim().isEmpty ? cap : parseRedeemPoints(pointsText, cap: cap);
    loyaltyAmount = pointsValue(points, loyalty.pointValue);
  }
  var depositAmount = 0.0;
  if (depositOn && deposit != null && deposit.available) {
    final value = double.tryParse(deposit.amount) ?? 0;
    final room = _paise(due - loyaltyAmount);
    depositAmount = value < room ? value : (room < 0 ? 0 : room);
  }
  return PayExtras(
    points: points,
    loyaltyAmount: loyaltyAmount,
    depositAmount: depositAmount,
    depositMethod: deposit?.method ?? 'CASH',
  );
}
