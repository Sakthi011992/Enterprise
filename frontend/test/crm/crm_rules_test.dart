import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/crm/data/crm_models.dart';
import 'package:pos_billing/features/crm/domain/crm_rules.dart';
import 'package:pos_billing/features/crm/domain/pay_extras.dart';

void main() {
  group('birthday', () {
    test('DD-MM becomes year 2000', () {
      expect(birthdayToWire('22-11'), '2000-11-22');
      expect(birthdayToWire('5/3'), '2000-03-05');
    });

    test('DD-MM-YYYY keeps the year', () {
      expect(birthdayToWire('14-12-1988'), '1988-12-14');
    });

    test('empty is null and a bad date is an empty string', () {
      expect(birthdayToWire(''), isNull);
      expect(birthdayToWire('31-02'), '');
      expect(birthdayToWire('12-13'), '');
      expect(birthdayToWire('hello'), '');
    });

    test('29 Feb is allowed because 2000 is a leap year', () {
      expect(birthdayToWire('29-02'), '2000-02-29');
    });

    test('field text drops the placeholder year', () {
      expect(birthdayFieldText('2000-11-22'), '22-11');
      expect(birthdayFieldText('1988-12-14'), '14-12-1988');
      expect(birthdayFieldText(null), '');
    });

    test('display text is day and month', () {
      expect(birthdayDisplay('2000-12-14'), '14 Dec');
      expect(birthdayDisplay(null), '');
    });
  });

  group('validateCustomerForm', () {
    CustomerFormErrors check({
      String name = 'Anita P',
      String phone = '',
      String email = '',
      String birthday = '',
      String notes = '',
    }) =>
        validateCustomerForm(name: name, phone: phone, email: email, birthday: birthday, notes: notes);

    test('a name alone is valid', () {
      expect(check().hasErrors, isFalse);
    });

    test('name is required', () {
      expect(check(name: '  ').name, CustomerFieldError.required);
    });

    test('phone must be a real number when given', () {
      expect(check(phone: '12').phone, CustomerFieldError.invalid);
      expect(check(phone: '98765 43210').phone, isNull);
    });

    test('email and birthday are checked', () {
      expect(check(email: 'nope').email, CustomerFieldError.invalid);
      expect(check(email: 'a@b.in').email, isNull);
      expect(check(birthday: '40-01').birthday, CustomerFieldError.invalid);
    });

    test('notes stop at 500 characters', () {
      expect(check(notes: 'x' * 501).notes, CustomerFieldError.tooLong);
      expect(check(notes: 'x' * 500).notes, isNull);
    });
  });

  group('validateAdjust', () {
    test('a valid adjustment has no error', () {
      expect(validateAdjust(points: '100', reason: 'Complaint goodwill', balance: 0), isNull);
      expect(validateAdjust(points: '+100', reason: 'Complaint goodwill', balance: 0), isNull);
    });

    test('zero, empty and text points are refused', () {
      expect(validateAdjust(points: '0', reason: 'abc', balance: 5), AdjustError.zero);
      expect(validateAdjust(points: '', reason: 'abc', balance: 5), AdjustError.zero);
      expect(validateAdjust(points: 'ten', reason: 'abc', balance: 5), AdjustError.notANumber);
    });

    test('more than 100000 points is refused', () {
      expect(validateAdjust(points: '100001', reason: 'abc', balance: 0), AdjustError.tooLarge);
    });

    test('the reason needs 3 to 120 characters', () {
      expect(validateAdjust(points: '5', reason: 'ab', balance: 0), AdjustError.reasonShort);
      expect(validateAdjust(points: '5', reason: 'x' * 121, balance: 0), AdjustError.reasonLong);
    });

    test('the balance cannot go below zero', () {
      expect(validateAdjust(points: '-50', reason: 'abc', balance: 40), AdjustError.negativeBalance);
      expect(validateAdjust(points: '-40', reason: 'abc', balance: 40), isNull);
    });
  });

  test('erase needs the exact word', () {
    expect(eraseConfirmed('ERASE'), isTrue);
    expect(eraseConfirmed(' ERASE '), isTrue);
    expect(eraseConfirmed('erase'), isFalse);
  });

  test('formatCount groups the Indian way', () {
    expect(formatCount(4820), '4,820');
    expect(formatCount(124000), '1,24,000');
    expect(formatCount(-1240), '-1,240');
  });

  group('points maths', () {
    test('redeemCap is limited by points and by what the share still owes', () {
      expect(redeemCap(redeemable: 48, pointValue: 0.25, due: 1000), 48);
      expect(redeemCap(redeemable: 48, pointValue: 0.25, due: 6), 24);
      expect(redeemCap(redeemable: 0, pointValue: 0.25, due: 1000), 0);
      expect(redeemCap(redeemable: 48, pointValue: 0.25, due: 0), 0);
    });

    test('parseRedeemPoints caps and ignores junk', () {
      expect(parseRedeemPoints('40', cap: 48), 40);
      expect(parseRedeemPoints('90', cap: 48), 48);
      expect(parseRedeemPoints('-3', cap: 48), 0);
      expect(parseRedeemPoints('x', cap: 48), 0);
    });

    test('pointsValue rounds to paise', () {
      expect(pointsValue(40, 0.25), 10);
      expect(pointsValue(3, 0.25), 0.75);
    });
  });

  group('tiers', () {
    CrmLoyaltyTierDraft tier(String key, num spend, [num mult = 1, String name = 'T']) =>
        CrmLoyaltyTierDraft(key: key, name: name, minLifetimeSpend: spend, multiplier: mult);

    test('the default ladder is valid', () {
      expect(validateTiers([tier('MEMBER', 0), tier('SILVER', 50000, 1.25), tier('GOLD', 150000, 1.5)]), isNull);
    });

    test('catches each mistake', () {
      expect(validateTiers([]), TierError.empty);
      expect(validateTiers([tier('A', 100)]), TierError.firstNotZero);
      expect(validateTiers([tier('A', 0), tier('B', 0)]), TierError.notAscending);
      expect(validateTiers([tier('A', 0), tier('A', 10)]), TierError.duplicateKey);
      expect(validateTiers([tier('A', 0, 0.5)]), TierError.multiplierRange);
      expect(validateTiers([tier('A', 0, 11)]), TierError.multiplierRange);
      expect(validateTiers([tier('A', 0, 1, ' ')]), TierError.nameMissing);
    });

    test('nextTierKey skips keys in use', () {
      expect(nextTierKey(['MEMBER', 'SILVER', 'GOLD']), 'TIER_4');
      expect(nextTierKey(['MEMBER', 'TIER_2']), 'TIER_3');
    });
  });

  group('resolvePayExtras', () {
    const loyalty = OrderLoyalty(
      customerId: 'c-1',
      balance: 48,
      redeemablePoints: 48,
      redeemableValue: '12.00',
      pointValue: 0.25,
    );
    const deposit = ReservationDeposit(reservationId: 'r-1', amount: '1500.00', method: 'UPI');

    test('nothing is applied until it is switched on', () {
      final x = resolvePayExtras(due: 1000, loyalty: loyalty, deposit: deposit);
      expect(x.isNone, isTrue);
    });

    test('points default to the most allowed', () {
      final x = resolvePayExtras(due: 1000, loyalty: loyalty, loyaltyOn: true);
      expect(x.points, 48);
      expect(x.loyaltyAmount, 12);
    });

    test('typed points are capped at the redeemable amount', () {
      final x = resolvePayExtras(due: 1000, loyalty: loyalty, loyaltyOn: true, pointsText: '40');
      expect(x.points, 40);
      expect(x.loyaltyAmount, 10);
      final over = resolvePayExtras(due: 1000, loyalty: loyalty, loyaltyOn: true, pointsText: '500');
      expect(over.points, 48);
    });

    test('a share smaller than the points value caps the points', () {
      final x = resolvePayExtras(due: 5, loyalty: loyalty, loyaltyOn: true);
      expect(x.points, 20);
      expect(x.loyaltyAmount, 5);
    });

    test('an order without a customer redeems nothing', () {
      final x = resolvePayExtras(due: 1000, loyalty: const OrderLoyalty(), loyaltyOn: true);
      expect(x.points, 0);
    });

    test('the deposit is capped at what is due and keeps its method', () {
      final big = resolvePayExtras(due: 1000, deposit: deposit, depositOn: true);
      expect(big.depositAmount, 1000);
      expect(big.depositMethod, 'UPI');
      final small = resolvePayExtras(due: 4000, deposit: deposit, depositOn: true);
      expect(small.depositAmount, 1500);
    });

    test('points come off before the deposit', () {
      final x = resolvePayExtras(
        due: 1000,
        loyalty: loyalty,
        loyaltyOn: true,
        deposit: deposit,
        depositOn: true,
      );
      expect(x.loyaltyAmount, 12);
      expect(x.depositAmount, 988);
    });

    test('a missing deposit adds nothing', () {
      final x = resolvePayExtras(due: 1000, deposit: const ReservationDeposit(), depositOn: true);
      expect(x.hasDeposit, isFalse);
    });
  });
}
