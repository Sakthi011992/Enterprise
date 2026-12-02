import 'package:flutter_test/flutter_test.dart';
import 'package:pos_billing/features/accounting/domain/ledger_rules.dart';

void main() {
  group('money', () {
    test('parsePaise reads plain decimals, commas, signs and rounds a third decimal half up', () {
      expect(parsePaise('1234.50'), 123450);
      expect(parsePaise('1,23,456'), 12345600);
      expect(parsePaise('0.5'), 50);
      expect(parsePaise('.25'), 25);
      expect(parsePaise('10.'), 1000);
      expect(parsePaise('-330'), -33000);
      expect(parsePaise('−330.00'), -33000);
      expect(parsePaise('+7'), 700);
      expect(parsePaise('1.005'), 101);
      expect(parsePaise('1.004'), 100);
    });

    test('parsePaise refuses anything that is not a plain number', () {
      expect(parsePaise(null), isNull);
      expect(parsePaise(''), isNull);
      expect(parsePaise('  '), isNull);
      expect(parsePaise('abc'), isNull);
      expect(parsePaise('1.2.3'), isNull);
      expect(parsePaise('12abc'), isNull);
      expect(parsePaise('-'), isNull);
    });

    test('paiseText is the 2 decimal wire format', () {
      expect(paiseText(123450), '1234.50');
      expect(paiseText(5), '0.05');
      expect(paiseText(0), '0.00');
      expect(paiseText(-33000), '-330.00');
      expect(moneyText('62400'), '62400.00');
      expect(moneyText(null), '0.00');
      expect(moneyText(12.5), '12.50');
    });

    test('inr groups in lakhs, keeps two decimals and marks negatives with a minus', () {
      expect(inr(12345600), '₹1,23,456.00');
      expect(inr(0), '₹0.00');
      expect(inr(-33000), '−₹330.00');
      expect(inrPlain(6240000), '62,400.00');
      expect(inrText('13924'), '₹13,924.00');
    });
  });

  group('dates', () {
    test('parseIsoDate is strict', () {
      expect(parseIsoDate('2026-11-20'), DateTime(2026, 11, 20));
      expect(parseIsoDate(' 2026-11-20 '), DateTime(2026, 11, 20));
      expect(parseIsoDate('2026-02-30'), isNull);
      expect(parseIsoDate('20-11-2026'), isNull);
      expect(parseIsoDate('2026-1-5'), isNull);
      expect(parseIsoDate(null), isNull);
      expect(isoDate(DateTime(2026, 3, 4)), '2026-03-04');
    });

    test('shortDate', () {
      expect(shortDate('2026-11-20'), '20 Nov 2026');
      expect(shortDate('2026-11-20T00:00:00.000Z'), '20 Nov 2026');
      expect(shortDate('soon'), 'soon');
    });

    test('period presets', () {
      final now = DateTime(2026, 11, 25);
      expect(presetRange(PlPreset.thisMonth, now), (from: '2026-11-01', to: '2026-11-30'));
      expect(presetRange(PlPreset.lastMonth, now), (from: '2026-10-01', to: '2026-10-31'));
      expect(presetRange(PlPreset.fyToDate, now), (from: '2026-04-01', to: '2026-11-25'));
      expect(presetRange(PlPreset.custom, now), isNull);
    });

    test('last month crosses a year, the financial year starts in the previous year before April', () {
      final now = DateTime(2027, 1, 10);
      expect(presetRange(PlPreset.lastMonth, now), (from: '2026-12-01', to: '2026-12-31'));
      expect(presetRange(PlPreset.fyToDate, now), (from: '2026-04-01', to: '2027-01-10'));
      expect(presetRange(PlPreset.fyToDate, now, fyStartMonth: 1), (from: '2027-01-01', to: '2027-01-10'));
      expect(presetRange(PlPreset.thisMonth, DateTime(2028, 2, 3)), (from: '2028-02-01', to: '2028-02-29'));
    });

    test('dateRangeProblem', () {
      expect(dateRangeProblem('2026-11-01', '2026-11-30'), isNull);
      expect(dateRangeProblem('2026-11-01', '2026-11-01'), isNull);
      expect(dateRangeProblem('2026-12-01', '2026-11-30'), 'order');
      expect(dateRangeProblem('nope', '2026-11-30'), 'invalid');
    });
  });

  group('ledger', () {
    test('runningBalances follows the normal side of the account', () {
      final movements = [
        (debit: 20000000, credit: 0),
        (debit: 0, credit: 1000000),
        (debit: 0, credit: 6240000),
      ];
      expect(runningBalances(0, movements, debitNormal: true), [20000000, 19000000, 12760000]);
      expect(runningBalances(0, movements, debitNormal: false), [-20000000, -19000000, -12760000]);
      expect(isDebitNormal('ASSET'), isTrue);
      expect(isDebitNormal('EXPENSE'), isTrue);
      expect(isDebitNormal('INCOME'), isFalse);
      expect(isDebitNormal('LIABILITY'), isFalse);
    });
  });

  group('manual journal check', () {
    test('a balanced two line journal can be posted', () {
      final c = checkJournal(const [
        JournalLineInput(accountId: 'a', debit: '1,000.00'),
        JournalLineInput(accountId: 'b', credit: '1000'),
      ]);
      expect(c.totalDebit, 100000);
      expect(c.totalCredit, 100000);
      expect(c.balanced, isTrue);
      expect(c.canPost, isTrue);
      expect(c.difference, 0);
    });

    test('out by a paisa is not balanced', () {
      final c = checkJournal(const [
        JournalLineInput(accountId: 'a', debit: '1000.01'),
        JournalLineInput(accountId: 'b', credit: '1000.00'),
      ]);
      expect(c.balanced, isFalse);
      expect(c.canPost, isFalse);
      expect(c.difference, 1);
    });

    test('needs two lines, an account on each, and exactly one side per line', () {
      expect(checkJournal(const [JournalLineInput(accountId: 'a', debit: '5')]).enoughLines, isFalse);
      final c = checkJournal(const [
        JournalLineInput(debit: '10'),
        JournalLineInput(accountId: 'b', debit: '5', credit: '5'),
        JournalLineInput(accountId: 'c'),
        JournalLineInput(accountId: 'd', debit: 'x'),
      ]);
      expect(c.lineProblems[0], JournalLineProblem.noAccount);
      expect(c.lineProblems[1], JournalLineProblem.bothSides);
      expect(c.lineProblems[2], JournalLineProblem.amountMissing);
      expect(c.lineProblems[3], JournalLineProblem.invalidAmount);
      expect(c.canPost, isFalse);
    });

    test('negative amounts and an all zero journal are refused', () {
      expect(
        checkJournal(const [
          JournalLineInput(accountId: 'a', debit: '-5'),
          JournalLineInput(accountId: 'b', credit: '5'),
        ]).canPost,
        isFalse,
      );
      expect(
        checkJournal(const [JournalLineInput(accountId: 'a'), JournalLineInput(accountId: 'b')]).balanced,
        isFalse,
      );
    });
  });

  group('bank match check', () {
    test('no selection', () {
      final c = checkBankMatch(1000000, const []);
      expect(c.kind, BankMatchKind.empty);
      expect(c.ok, isFalse);
    });

    test('several lines that add up to the bank amount match exactly', () {
      final c = checkBankMatch(234000, const [
        (paise: 100000, accountKey: 'BANK'),
        (paise: 134000, accountKey: 'BANK'),
      ]);
      expect(c.kind, BankMatchKind.exact);
      expect(c.ok, isTrue);
      expect(c.selectedPaise, 234000);
    });

    test('one card settlement larger than the bank amount is a clearing match with a fee', () {
      final c = checkBankMatch(9161000, const [(paise: 9230000, accountKey: 'CARD_CLEARING')]);
      expect(c.kind, BankMatchKind.clearingFee);
      expect(c.ok, isTrue);
      expect(c.diffPaise, 69000);
    });

    test('UPI clearing works the same way', () {
      expect(checkBankMatch(9900, const [(paise: 10000, accountKey: 'UPI_CLEARING')]).kind, BankMatchKind.clearingFee);
    });

    test('a fee is only allowed for a single clearing line', () {
      expect(checkBankMatch(9900, const [(paise: 10000, accountKey: 'BANK')]).kind, BankMatchKind.mismatch);
      expect(
        checkBankMatch(15000, const [
          (paise: 10000, accountKey: 'CARD_CLEARING'),
          (paise: 6000, accountKey: 'CARD_CLEARING'),
        ]).kind,
        BankMatchKind.mismatch,
      );
      // The clearing line must be larger: a smaller one is a plain mismatch.
      final c = checkBankMatch(10000, const [(paise: 9000, accountKey: 'CARD_CLEARING')]);
      expect(c.kind, BankMatchKind.mismatch);
      expect(c.diffPaise, -1000);
    });
  });

  group('percent and keys', () {
    test('marginPercent has one decimal and no floating point', () {
      expect(marginPercent(12600000, 18000000), '70.0');
      expect(marginPercent(3000000, 5000000), '60.0');
      expect(marginPercent(1, 3), '33.3');
      expect(marginPercent(1, 8), '12.5');
      expect(marginPercent(1, 16), '6.3');
      expect(marginPercent(5, 0), '0.0');
      expect(marginPercent(-50000, 100000), '-50.0');
      expect(marginPercent(2, 3), '66.7');
    });

    test('categoryKeyFor makes a snake case key unique among the taken ones', () {
      expect(categoryKeyFor('Staff welfare', {}), 'staff_welfare');
      expect(categoryKeyFor('  Rent & Rates!  ', {}), 'rent_rates');
      expect(categoryKeyFor('Rent', {'rent'}), 'rent_2');
      expect(categoryKeyFor('Rent', {'rent', 'rent_2'}), 'rent_3');
      expect(categoryKeyFor('***', {}), 'category');
    });
  });
}
