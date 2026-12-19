import 'pos_format.dart';

/// How the entered tenders cover one share on the Pay screen. Pure, so the
/// tests can check it directly.
///
/// Payment rows carry the share's due only. The tip goes in `tipAmount`, not
/// into the payments (PLAN 1.3 point 7 and 1.4 POST /orders/:id/payments).
class TenderPlan {
  const TenderPlan({
    required this.due,
    required this.tip,
    required this.cashApplied,
    required this.upiApplied,
    required this.cardApplied,
    required this.changeToGive,
    this.loyaltyApplied = 0,
    this.depositApplied = 0,
    this.houseApplied = 0,
  });

  /// The share's due, two decimals.
  final double due;

  /// Tip on top of the due, two decimals.
  final double tip;

  /// Cash, UPI and card portions of [due]. Each is two decimals.
  final double cashApplied;
  final double upiApplied;
  final double cardApplied;

  /// Cash handed over, minus the cash applied and the tip. Never negative.
  final double changeToGive;

  /// Phase 6: rupees paid with loyalty points and with a reservation deposit.
  /// Both come off the due before cash, UPI and card.
  final double loyaltyApplied;
  final double depositApplied;

  /// Phase 7: rupees charged to the customer's house account. Comes off the
  /// due after points and deposit, before cash, UPI and card.
  final double houseApplied;

  double get applied =>
      loyaltyApplied + depositApplied + houseApplied + cashApplied + upiApplied + cardApplied;

  /// Still to pay on this share. Zero or below means covered.
  double get remaining => roundPaise(due - applied);

  bool get isCovered => remaining <= 0.001 && due > 0;

  /// Tip the staff entered, in the wire form the payments body expects.
  String? get tipWire => tip > 0 ? wireMoney(tip) : null;
}

/// Works out the portions from the tenders.
///
/// [loyalty] and [deposit] (Phase 6) are rupees already settled by points and
/// by a reservation deposit; they come off the due first, points before the
/// deposit. [house] (Phase 7) is what goes on the customer's house account;
/// it comes next. Cash goes after that, up to what is left.
///
/// Cash goes first, up to the due. UPI takes what is left after cash, up to its
/// amount. Card takes the rest when on. The change is cash minus cash applied minus
/// the tip, which matches the Pay board.
TenderPlan planTender({
  required double due,
  required String tipChoice,
  double customTip = 0,
  required double cash,
  required bool useUpi,
  double upi = 0,
  required bool useCard,
  double loyalty = 0,
  double deposit = 0,
  double house = 0,
}) {
  final dueRounded = roundPaise(due < 0 ? 0 : due);
  final tip = switch (tipChoice) {
    '5' => roundPaise(dueRounded * 0.05),
    '10' => roundPaise(dueRounded * 0.10),
    'custom' => roundPaise(customTip < 0 ? 0 : customTip),
    _ => 0.0,
  };
  final loyaltyApplied = roundPaise(loyalty <= 0 ? 0 : (loyalty < dueRounded ? loyalty : dueRounded));
  final afterLoyalty = roundPaise(dueRounded - loyaltyApplied);
  final depositApplied = roundPaise(deposit <= 0 ? 0 : (deposit < afterLoyalty ? deposit : afterLoyalty));
  final afterDeposit = roundPaise(afterLoyalty - depositApplied);
  final houseApplied = roundPaise(house <= 0 ? 0 : (house < afterDeposit ? house : afterDeposit));
  final tenderDue = roundPaise(afterDeposit - houseApplied);
  final cashApplied = roundPaise(cash <= 0 ? 0 : (cash < tenderDue ? cash : tenderDue));
  final afterCash = roundPaise(tenderDue - cashApplied);
  final upiApplied = useUpi
      ? roundPaise(upi <= 0 ? 0 : (upi < afterCash ? upi : afterCash))
      : 0.0;
  final cardApplied = useCard ? roundPaise(afterCash - upiApplied) : 0.0;
  final change = cash <= 0 ? 0.0 : roundPaise(cash - cashApplied - tip);
  return TenderPlan(
    due: dueRounded,
    tip: tip,
    cashApplied: cashApplied,
    upiApplied: upiApplied,
    cardApplied: cardApplied,
    changeToGive: change < 0 ? 0 : change,
    loyaltyApplied: loyaltyApplied,
    depositApplied: depositApplied,
    houseApplied: houseApplied,
  );
}

/// Quick cash amounts on the keypad.
const quickCashAmounts = [500, 1000, 2000];

/// What the guest pays by UPI or card: the [applied] portion, plus the tip when
/// no cash was given (with cash, the tip comes out of the change instead, as
/// [planTender] works it out).
///
/// Example: due ₹1,000, tip 10% (₹100), no cash, UPI → ₹1,100 on the QR.
/// With ₹500 cash first → UPI ₹500, and the tip is taken from the cash.
double nonCashAmount(double applied, TenderPlan plan, double cash) =>
    roundPaise(applied + (cash > 0 ? 0 : plan.tip));

/// The UPI "pay" link a QR carries (NPCI UPI linking spec): payee address,
/// payee name, amount with two decimals, INR, and a note the guest sees.
/// Values are percent-encoded (spaces as %20, which every UPI app reads;
/// some read "+" literally).
///
/// Example: `upi://pay?pa=venue%40okbank&pn=Hop%20House&am=2216.00&cu=INR&tn=Order%20A-1`
String upiPayUri({
  required String upiId,
  String? payeeName,
  required double amount,
  String? note,
}) {
  final params = <String, String>{
    'pa': upiId.trim(),
    if (payeeName != null && payeeName.trim().isNotEmpty) 'pn': payeeName.trim(),
    'am': wireMoney(roundPaise(amount)),
    'cu': 'INR',
    if (note != null && note.trim().isNotEmpty) 'tn': note.trim(),
  };
  final query = params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
  return 'upi://pay?$query';
}
