import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/data/accounting_models.dart';
import 'package:pos_billing/features/accounting/domain/pay_house.dart';
import 'package:pos_billing/features/pos/presentation/pay_math.dart';

const hotel = HouseAccountInfo(customerId: 'c-hotel', enabled: true, creditLimit: '50000.00', balance: '15500.00');
const seaView = HouseAccountInfo(customerId: 'c-sea', enabled: true, creditLimit: '25000.00', balance: '26000.00');
const noLimit = HouseAccountInfo(customerId: 'c-free', enabled: true, balance: '900.00');
const disabled = HouseAccountInfo(customerId: 'c-off', enabled: false, creditLimit: '5000.00');

void main() {
  group('house option', () {
    test('offered only with an enabled account', () {
      expect(houseOptionAvailable(hotel), isTrue);
      expect(houseOptionAvailable(noLimit), isTrue);
      expect(houseOptionAvailable(disabled), isFalse);
      expect(houseOptionAvailable(null), isFalse);
    });

    test('over the limit means disabled', () {
      expect(houseOverLimit(hotel), isFalse);
      expect(houseOverLimit(seaView), isTrue);
      expect(houseOverLimit(noLimit), isFalse);
      expect(houseOverLimit(null), isFalse);
      // Exactly at the limit leaves no room either.
      expect(
        houseOverLimit(const HouseAccountInfo(customerId: 'x', enabled: true, creditLimit: '100.00', balance: '100.00')),
        isTrue,
      );
    });

    test('the cap is the due, or the room under the limit', () {
      expect(houseCap(hotel, 15500), 15500);
      expect(houseCap(hotel, 40000), 34500);
      expect(houseCap(seaView, 1000), 0);
      expect(houseCap(noLimit, 1234.5), 1234.5);
      expect(houseCap(disabled, 1000), 0);
      expect(houseCap(null, 1000), 0);
      expect(houseCap(hotel, 0), 0);
    });
  });

  group('resolve the amount', () {
    test('off means nothing', () {
      expect(resolveHouseAmount(due: 1000, info: hotel, on: false), 0);
    });

    test('an empty field means as much as allowed', () {
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true), 1000);
      expect(resolveHouseAmount(due: 40000, info: hotel, on: true), 34500);
    });

    test('a typed amount is used, capped at the allowed', () {
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true, text: '600'), 600);
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true, text: '5,000'), 1000);
      expect(resolveHouseAmount(due: 40000, info: hotel, on: true, text: '36000'), 34500);
    });

    test('bad or zero input is nothing', () {
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true, text: '0'), 0);
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true, text: 'abc'), 0);
      expect(resolveHouseAmount(due: 1000, info: hotel, on: true, text: '-5'), 0);
    });

    test('an over-limit account gets nothing even when on', () {
      expect(resolveHouseAmount(due: 1000, info: seaView, on: true), 0);
    });
  });

  group('planTender with a house line', () {
    test('house comes off after points and deposit, before cash', () {
      final plan = planTender(
        due: 1000,
        tipChoice: 'none',
        cash: 0,
        useUpi: false,
        useCard: false,
        loyalty: 12,
        deposit: 100,
        house: 600,
      );
      expect(plan.loyaltyApplied, 12);
      expect(plan.depositApplied, 100);
      expect(plan.houseApplied, 600);
      expect(plan.remaining, 288);
      expect(plan.isCovered, isFalse);
    });

    test('house plus cash covers the share', () {
      final plan = planTender(due: 1000, tipChoice: 'none', cash: 400, useUpi: false, useCard: false, house: 600);
      expect(plan.houseApplied, 600);
      expect(plan.cashApplied, 400);
      expect(plan.isCovered, isTrue);
      expect(plan.changeToGive, 0);
    });

    test('the whole bill on the account needs no other tender', () {
      final plan = planTender(due: 15500, tipChoice: 'none', cash: 0, useUpi: false, useCard: false, house: 15500);
      expect(plan.houseApplied, 15500);
      expect(plan.isCovered, isTrue);
    });

    test('house is capped at what is due and defaults to zero', () {
      final capped = planTender(due: 500, tipChoice: 'none', cash: 0, useUpi: false, useCard: false, house: 900);
      expect(capped.houseApplied, 500);
      final none = planTender(due: 500, tipChoice: 'none', cash: 500, useUpi: false, useCard: false);
      expect(none.houseApplied, 0);
      expect(none.applied, 500);
    });

    test('the tip is still on the full due and paid in cash', () {
      final plan = planTender(due: 1000, tipChoice: '10', cash: 500, useUpi: false, useCard: false, house: 500);
      expect(plan.tip, 100);
      expect(plan.cashApplied, 500);
      expect(plan.changeToGive, 0);
      expect(plan.isCovered, isTrue);
    });
  });
}
