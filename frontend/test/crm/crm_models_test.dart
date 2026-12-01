import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/crm/data/crm_models.dart';
import 'package:pos_billing/features/pos/data/pos_models.dart';

void main() {
  test('CustomerView parses with defaults for missing keys', () {
    final c = CrmCustomer.fromJson({
      'id': 'c-1',
      'name': 'Anita P',
      'phoneMasked': '98•••••20',
      'birthday': '2000-11-22',
      'tier': {'key': 'SILVER', 'name': 'Silver'},
      'pointsBalance': 1240,
      'visits': 14,
      'lifetimeSpend': '62300.00',
      'lastVisitAt': '2026-11-02T10:00:00.000Z',
      'consent': {'whatsapp': true, 'sms': false, 'email': false},
      'source': 'POS',
      'erased': false,
    });
    expect(c.tier.name, 'Silver');
    expect(c.pointsBalance, 1240);
    expect(c.lifetimeSpendValue, 62300);
    expect(c.consent.whatsapp, isTrue);
    expect(c.lastVisitAt, isNotNull);

    final bare = CrmCustomer.fromJson({'id': 'c-2', 'name': 'X'});
    expect(bare.tier.key, CrmTierKeys.member);
    expect(bare.lifetimeSpend, '0.00');
    expect(bare.phoneMasked, isNull);
  });

  test('customer detail reads visits and bookings', () {
    final d = CrmCustomerDetail.fromJson({
      'id': 'c-1',
      'name': 'Anita P',
      'visitsRecent': [
        {'orderId': 'o-1', 'invoiceNumber': 'INV-1', 'total': 1000, 'pointsEarned': 19, 'pointsRedeemed': 40},
      ],
      'reservationsUpcoming': [
        {
          'id': 'r-1',
          'startAt': '2026-11-22T16:00:00.000Z',
          'partySize': 6,
          'status': 'CONFIRMED',
          'tables': [
            {'id': 't-9', 'name': 'R9'},
          ],
        },
      ],
    });
    expect(d.visits.single.total, '1000.00');
    expect(d.visits.single.pointsRedeemed, 40);
    expect(d.upcoming.single.tableNames, ['R9']);
  });

  test('config round trips through JSON', () {
    const cfg = CrmConfig();
    final back = CrmConfig.fromJson(cfg.toJson());
    expect(back.earnPointsPer100, 2);
    expect(back.pointValue, 0.25);
    expect(back.tiers.map((t) => t.key), ['MEMBER', 'SILVER', 'GOLD']);
    expect(back.tiers[1].multiplier, 1.25);
    expect(back.lapsedDays, 60);
    expect(cfg.toJson()['loyalty'], containsPair('earnOnLiquor', false));
  });

  test('order loyalty and deposit parse the contract shapes', () {
    final l = OrderLoyalty.fromJson({
      'customerId': 'c-1',
      'balance': 48,
      'redeemable': {'points': 48, 'value': '12.00'},
      'pointValue': 0.25,
    });
    expect(l.hasCustomer, isTrue);
    expect(l.redeemablePoints, 48);
    expect(l.redeemableValue, '12.00');
    expect(OrderLoyalty.fromJson({'customerId': null}).hasCustomer, isFalse);

    final d = ReservationDeposit.fromJson({'reservationId': 'r-1', 'amount': '1500.00'});
    expect(d.available, isTrue);
    expect(d.method, 'CASH');
    expect(ReservationDeposit.fromJson({'reservationId': null}).available, isFalse);
  });

  test('list query only sends what is set', () {
    expect(const CrmCustomerQuery().toQuery(), {'page': 1, 'pageSize': 25});
    final q = const CrmCustomerQuery().copyWith(q: ' anita ', tier: 'GOLD', segment: CrmSegments.lapsed);
    expect(q.toQuery(), {'q': 'anita', 'tier': 'GOLD', 'segment': 'lapsed', 'page': 1, 'pageSize': 25});
    expect(const CrmCustomerQuery() == const CrmCustomerQuery(), isTrue);
  });

  test('input only sends the fields that were set', () {
    const input = CrmCustomerInput(name: 'A', consent: CrmConsent(whatsapp: true));
    expect(input.toJson(), {
      'name': 'A',
      'consent': {'whatsapp': true, 'sms': false, 'email': false},
    });
  });

  test('payment lines carry points and the deposit reference', () {
    const loyalty = PaymentInput(method: PaymentMethods.loyalty, amount: '10.00', points: 40);
    expect(loyalty.toJson(), {'method': 'LOYALTY', 'amount': '10.00', 'points': 40});
    const deposit = PaymentInput(
      method: 'UPI',
      amount: '1500.00',
      reference: PaymentMethods.reservationDepositReference,
    );
    expect(deposit.toJson()['reference'], 'RESERVATION_DEPOSIT');
    expect(deposit.toJson().containsKey('points'), isFalse);
  });

  test('order view reads the customer', () {
    final o = OrderView.fromJson({
      'id': 'o-1',
      'orderNumber': 'A-1',
      'totals': <String, dynamic>{},
      'customer': {'id': 'c-1', 'name': 'Anita P', 'tier': 'Silver', 'pointsBalance': 1240},
    });
    expect(o.customer?.name, 'Anita P');
    expect(o.customer?.tier, 'Silver');
    expect(o.customer?.pointsBalance, 1240);
    final none = OrderView.fromJson({'id': 'o-2', 'orderNumber': 'A-2', 'totals': <String, dynamic>{}});
    expect(none.customer, isNull);
  });
}
