import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/online/data/mock_online_repository.dart';
import 'package:pos_billing/features/online/domain/online_rules.dart';

void main() {
  test('paise parses plain amounts only', () {
    expect(paise('1195'), 119500);
    expect(paise('₹1,195.5'), 119550);
    expect(paise('-3'), -300);
    expect(paise('1.234'), isNull);
    expect(paise('abc'), isNull);
    expect(isAmount(''), isTrue);
    expect(isMoney(''), isFalse);
    expect(isMoney('-1'), isFalse);
  });

  test('paiseText keeps two decimals and the sign', () {
    expect(paiseText(87266), '872.66');
    expect(paiseText(-5), '-0.05');
  });

  test('settlement difference is zero when payout matches the orders', () {
    final d = settlementDifferencePaise(
      expected: 119500,
      commission: 22000,
      commissionGst: 3960,
      tds: 0,
      otherDeductions: 0,
      adjustments: 0,
      payout: 93540,
    );
    expect(d, 0);
    expect(
      settlementDifferencePaise(
        expected: 119500, commission: 22000, commissionGst: 3960, tds: 0, otherDeductions: 0, adjustments: 0, payout: 93000),
      -540,
    );
  });

  test('countdown label', () {
    expect(countdownLabel(125), '2:05');
    expect(countdownLabel(-4), '0:00');
  });

  test('validators', () {
    expect(isPincode('641002'), isTrue);
    expect(isPincode('64100'), isFalse);
    expect(isHhmm('23:30'), isTrue);
    expect(isHhmm('24:00'), isFalse);
    expect(wholeIn('15', 1, 120), 15);
    expect(wholeIn('0', 1, 120), isNull);
    expect(markupWire('10'), '10.00');
    expect(markupWire('101'), isNull);
  });

  test('board columns and actions follow the order lifecycle', () async {
    final repo = MockOnlineRepository();
    final orders = await repo.orders();
    final byId = {for (final o in orders) o.id: o};
    expect(boardColumnOf(byId[mockOrderSwiggyNew]!.status), BoardColumn.fresh);
    expect(actionsFor(byId[mockOrderSwiggyNew]!), [OnlineAction.accept, OnlineAction.reject]);
    // an aggregator partner order cannot be completed or cancelled from here once it is out
    final swg = byId[mockOrderSwiggyPreparing]!;
    expect(actionsFor(swg), [OnlineAction.ready, OnlineAction.cancel]);
    final own = byId[mockOrderOwnOut]!;
    expect(actionsFor(own), contains(OnlineAction.complete));
    expect(completeNeedsTender(own), isTrue);
    expect(dispatchNeedsRider(byId[mockOrderOwnReady]!), isTrue);
    expect(actionsFor(byId[mockOrderSwiggyDone]!), isEmpty);
  });
}
