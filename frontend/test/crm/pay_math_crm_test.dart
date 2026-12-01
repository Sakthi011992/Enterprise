import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/pos/presentation/pay_math.dart';

void main() {
  group('planTender with points and a deposit', () {
    test('points come off the due before cash', () {
      final plan = planTender(
        due: 1000,
        tipChoice: 'none',
        cash: 990,
        useUpi: false,
        useCard: false,
        loyalty: 10,
      );
      expect(plan.loyaltyApplied, 10);
      expect(plan.cashApplied, 990);
      expect(plan.isCovered, isTrue);
      expect(plan.remaining, 0);
    });

    test('the deposit alone can cover the whole share', () {
      final plan = planTender(
        due: 1500,
        tipChoice: 'none',
        cash: 0,
        useUpi: false,
        useCard: false,
        deposit: 1500,
      );
      expect(plan.depositApplied, 1500);
      expect(plan.cashApplied, 0);
      expect(plan.isCovered, isTrue);
    });

    test('a deposit bigger than the share is capped at what is due', () {
      final plan = planTender(
        due: 1000,
        tipChoice: 'none',
        cash: 0,
        useUpi: false,
        useCard: false,
        deposit: 1500,
      );
      expect(plan.depositApplied, 1000);
    });

    test('points, then deposit, then cash and card', () {
      final plan = planTender(
        due: 2000,
        tipChoice: 'none',
        cash: 500,
        useUpi: false,
        useCard: true,
        loyalty: 12,
        deposit: 1000,
      );
      expect(plan.loyaltyApplied, 12);
      expect(plan.depositApplied, 1000);
      expect(plan.cashApplied, 500);
      expect(plan.cardApplied, 488);
      expect(plan.isCovered, isTrue);
    });

    test('still to pay counts the points and deposit as paid', () {
      final plan = planTender(
        due: 1000,
        tipChoice: 'none',
        cash: 0,
        useUpi: false,
        useCard: false,
        loyalty: 10,
        deposit: 100,
      );
      expect(plan.remaining, 890);
      expect(plan.isCovered, isFalse);
    });

    test('the tip is still worked out on the full due', () {
      final plan = planTender(
        due: 1000,
        tipChoice: '5',
        cash: 1000,
        useUpi: false,
        useCard: false,
        deposit: 500,
      );
      expect(plan.tip, 50);
      expect(plan.cashApplied, 500);
      expect(plan.changeToGive, 450);
    });

    test('without points or a deposit nothing changes', () {
      final plan = planTender(due: 1019, tipChoice: 'none', cash: 1100, useUpi: false, useCard: false);
      expect(plan.loyaltyApplied, 0);
      expect(plan.depositApplied, 0);
      expect(plan.cashApplied, 1019);
    });
  });
}
